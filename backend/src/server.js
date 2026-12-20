import "dotenv/config";
import express from "express";
import helmet from "helmet";
import cors from "cors";
import rateLimit from "express-rate-limit";
import bcrypt from "bcryptjs";
import jwt from "jsonwebtoken";
import Database from "better-sqlite3";
import multer from "multer";
import { randomUUID, randomBytes, createHash } from "node:crypto";
import { mkdir, unlink } from "node:fs/promises";
import path from "node:path";
import { S3Client, PutObjectCommand, GetObjectCommand, DeleteObjectCommand, HeadObjectCommand } from "@aws-sdk/client-s3";
import { getSignedUrl } from "@aws-sdk/s3-request-presigner";

const required = ["JWT_SECRET","ADMIN_EMAIL","ADMIN_PASSWORD_HASH","S3_ENDPOINT","S3_BUCKET","S3_ACCESS_KEY_ID","S3_SECRET_ACCESS_KEY"];
for (const key of required) if (!process.env[key]) throw new Error(`Missing required environment variable: ${key}`);
if (process.env.JWT_SECRET.length < 32) throw new Error("JWT_SECRET must contain at least 32 characters.");
if (!/^\$2[aby]\$/.test(process.env.ADMIN_PASSWORD_HASH)) throw new Error("ADMIN_PASSWORD_HASH must be a bcrypt hash; generate it with the password-hash script.");
const PORT = Number(process.env.PORT || 8080);
const QUOTA = Number(process.env.USER_STORAGE_QUOTA_BYTES || 107374182400);
const MAX_UPLOAD = Number(process.env.MAX_UPLOAD_BYTES || 2147483648);
const DATA_DIR = path.dirname(process.env.DATABASE_PATH || "/app/data/troll-store.sqlite");
await mkdir(DATA_DIR, { recursive: true });
await mkdir(path.join(DATA_DIR, "tmp"), { recursive: true });
const db = new Database(process.env.DATABASE_PATH || "/app/data/troll-store.sqlite");
db.pragma("journal_mode = WAL");
db.pragma("foreign_keys = ON");
db.exec(`
CREATE TABLE IF NOT EXISTS users (
 id TEXT PRIMARY KEY, email TEXT NOT NULL UNIQUE, password_hash TEXT NOT NULL,
 role TEXT NOT NULL DEFAULT 'user', used_bytes INTEGER NOT NULL DEFAULT 0,
 created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE TABLE IF NOT EXISTS files (
 id TEXT PRIMARY KEY, user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
 object_key TEXT NOT NULL UNIQUE, original_name TEXT NOT NULL, mime_type TEXT NOT NULL,
 size_bytes INTEGER NOT NULL, created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX IF NOT EXISTS files_user_idx ON files(user_id, created_at DESC);
CREATE TABLE IF NOT EXISTS licenses (
 id TEXT PRIMARY KEY, code_hash TEXT NOT NULL UNIQUE, plan TEXT NOT NULL,
 status TEXT NOT NULL DEFAULT 'active', user_id TEXT REFERENCES users(id),
 expires_at TEXT NOT NULL, created_by TEXT NOT NULL REFERENCES users(id),
 created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX IF NOT EXISTS licenses_user_idx ON licenses(user_id, expires_at);
CREATE TABLE IF NOT EXISTS upload_reservations (
 id TEXT PRIMARY KEY, user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
 reserved_bytes INTEGER NOT NULL, created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);
`);
const adminEmail = process.env.ADMIN_EMAIL.trim().toLowerCase();
const admin = db.prepare("SELECT id FROM users WHERE email=?").get(adminEmail);
if (!admin) db.prepare("INSERT INTO users(id,email,password_hash,role) VALUES(?,?,?,'admin')").run(randomUUID(),adminEmail,process.env.ADMIN_PASSWORD_HASH);
else db.prepare("UPDATE users SET role='admin', password_hash=? WHERE email=?").run(process.env.ADMIN_PASSWORD_HASH,adminEmail);

// A process restart means any unfinished upload reservations are abandoned.
const staleReservations=db.prepare("SELECT user_id,COALESCE(SUM(reserved_bytes),0) bytes FROM upload_reservations GROUP BY user_id").all();
db.transaction(()=>{
 for(const reservation of staleReservations) {
  db.prepare("UPDATE users SET used_bytes=MAX(0,used_bytes-?) WHERE id=?").run(reservation.bytes,reservation.user_id);
 }
 db.prepare("DELETE FROM upload_reservations").run();
})();
const s3 = new S3Client({
 endpoint: process.env.S3_ENDPOINT, region: process.env.S3_REGION || "auto",
 forcePathStyle: true,
 credentials: { accessKeyId: process.env.S3_ACCESS_KEY_ID, secretAccessKey: process.env.S3_SECRET_ACCESS_KEY }
});
const app = express();
app.disable("x-powered-by");
app.use(helmet());
app.use(cors({ origin: process.env.APP_ORIGIN === "*" ? true : (process.env.APP_ORIGIN || "").split(",").filter(Boolean), credentials: false }));
app.use(express.json({ limit: "32kb" }));
app.use("/api", rateLimit({ windowMs: 60_000, limit: 90, standardHeaders: "draft-7", legacyHeaders: false }));
const upload = multer({ dest: path.join(DATA_DIR,"tmp"), limits: { fileSize: MAX_UPLOAD, files: 1 } });

function issueToken(user) {
 return jwt.sign({ sub:user.id, role:user.role, email:user.email }, process.env.JWT_SECRET, { expiresIn:"12h", issuer:"troll-store-api", audience:"troll-store-app" });
}
function auth(req,res,next) {
 const value = req.headers.authorization || "";
 if (!value.startsWith("Bearer ")) return res.status(401).json({error:"Authentication required"});
 try {
  req.claims = jwt.verify(value.slice(7),process.env.JWT_SECRET,{issuer:"troll-store-api",audience:"troll-store-app"});
  req.user = db.prepare("SELECT id,email,role,used_bytes FROM users WHERE id=?").get(req.claims.sub);
  if (!req.user) return res.status(401).json({error:"Account no longer exists"});
  next();
 } catch { return res.status(401).json({error:"Invalid or expired token"}); }
}
function adminOnly(req,res,next) {
 if (req.user?.role !== "admin") return res.status(403).json({error:"Administrator permission required"});
 next();
}
const register = db.prepare("INSERT INTO users(id,email,password_hash) VALUES(?,?,?)");
app.get("/health",(_req,res)=>res.json({ok:true,service:"troll-store-api",version:"1.0.0"}));
app.post("/api/auth/register",rateLimit({windowMs:3600000,limit:8}),async(req,res)=>{
 const email=String(req.body?.email||"").trim().toLowerCase(), password=String(req.body?.password||"");
 if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || email.length>254) return res.status(400).json({error:"Valid email required"});
 if (password.length<12 || password.length>128) return res.status(400).json({error:"Password must be 12–128 characters"});
 try {
  const id=randomUUID(), hash=await bcrypt.hash(password,12);
  register.run(id,email,hash);
  const user=db.prepare("SELECT id,email,role,used_bytes FROM users WHERE id=?").get(id);
  res.status(201).json({token:issueToken(user),user,quotaBytes:QUOTA});
 } catch(e) { if (String(e.code).includes("CONSTRAINT")) return res.status(409).json({error:"Email already registered"}); throw e; }
});
app.post("/api/auth/login",rateLimit({windowMs:900000,limit:10}),async(req,res)=>{
 const email=String(req.body?.email||"").trim().toLowerCase(), password=String(req.body?.password||"");
 const user=db.prepare("SELECT * FROM users WHERE email=?").get(email);
 if (!user || !(await bcrypt.compare(password,user.password_hash))) return res.status(401).json({error:"Email or password is incorrect"});
 res.json({token:issueToken(user),user:{id:user.id,email:user.email,role:user.role,used_bytes:user.used_bytes},quotaBytes:QUOTA});
});
app.get("/api/me",auth,(req,res)=>res.json({user:req.user,quotaBytes:QUOTA}));
app.get("/api/admin/overview",auth,adminOnly,(_req,res)=>{
 const users=db.prepare("SELECT COUNT(*) count FROM users").get().count;
 const files=db.prepare("SELECT COUNT(*) count,COALESCE(SUM(size_bytes),0) bytes FROM files").get();
 const licenses=db.prepare("SELECT COUNT(*) count FROM licenses").get().count;
 res.json({users,files:files.count,licenses,storedBytes:files.bytes,perUserQuotaBytes:QUOTA});
});
app.post("/api/admin/licenses",auth,adminOnly,(req,res)=>{
 const durationDays=Number(req.body?.durationDays);
 if(!Number.isInteger(durationDays) || durationDays<1 || durationDays>3650) return res.status(400).json({error:"durationDays must be between 1 and 3650"});
 const code="TSVIP-"+randomBytes(24).toString("base64url");
 const id=randomUUID(), expiresAt=new Date(Date.now()+durationDays*86400000).toISOString();
 const codeHash=createHash("sha256").update(code).digest("hex");
 db.prepare("INSERT INTO licenses(id,code_hash,plan,expires_at,created_by) VALUES(?,?,'vip',?,?)").run(id,codeHash,expiresAt,req.user.id);
 res.status(201).json({id,code,plan:"vip",expiresAt});
});
app.get("/api/admin/licenses",auth,adminOnly,(_req,res)=>{
 const licenses=db.prepare("SELECT l.id,l.plan,l.status,l.expires_at,l.created_at,u.email AS assigned_to FROM licenses l LEFT JOIN users u ON u.id=l.user_id ORDER BY l.created_at DESC LIMIT 200").all();
 res.json({licenses});
});
app.post("/api/vip/activate",auth,rateLimit({windowMs:900000,limit:8}),(req,res)=>{
 const code=String(req.body?.code||"").trim();
 if(code.length<20 || code.length>128) return res.status(400).json({error:"Invalid or unavailable VIP code"});
 const hash=createHash("sha256").update(code).digest("hex");
 const license=db.prepare("SELECT * FROM licenses WHERE code_hash=?").get(hash);
 if(!license || license.status!=="active" || license.expires_at<=new Date().toISOString()) return res.status(400).json({error:"Invalid, expired, or unavailable VIP code"});
 if(license.user_id && license.user_id!==req.user.id) return res.status(409).json({error:"This VIP code is already assigned to another account"});
 db.prepare("UPDATE licenses SET user_id=? WHERE id=?").run(req.user.id,license.id);
 res.json({active:true,plan:license.plan,expiresAt:license.expires_at});
});
app.get("/api/vip/status",auth,(req,res)=>{
 const license=db.prepare("SELECT plan,expires_at FROM licenses WHERE user_id=? AND status='active' AND expires_at>? ORDER BY expires_at DESC LIMIT 1").get(req.user.id,new Date().toISOString());
 res.json(license?{active:true,plan:license.plan,expiresAt:license.expires_at}:{active:false,plan:null,expiresAt:null});
});
app.get("/api/cloud/files",auth,(req,res)=>{
 const rows=db.prepare("SELECT id,original_name,mime_type,size_bytes,created_at FROM files WHERE user_id=? ORDER BY created_at DESC").all(req.user.id);
 res.json({files:rows,usedBytes:req.user.used_bytes,quotaBytes:QUOTA});
});
app.post("/api/cloud/upload",auth,upload.single("file"),async(req,res)=>{
 if (!req.file) return res.status(400).json({error:"A file is required"});
 const file=req.file, id=randomUUID(), key=`users/${req.user.id}/${id}`;
 const safeName=path.basename(file.originalname).replace(/[\\/\r\n"]/g,"_").slice(0,240) || "upload.bin";
 const reservationId=randomUUID();
 const reserve=db.transaction(()=>{
  const current=db.prepare("SELECT used_bytes FROM users WHERE id=?").get(req.user.id);
  if (!current || current.used_bytes + file.size > QUOTA) throw new Error("QUOTA_EXCEEDED");
  db.prepare("UPDATE users SET used_bytes=used_bytes+? WHERE id=?").run(file.size,req.user.id);
  db.prepare("INSERT INTO upload_reservations(id,user_id,reserved_bytes) VALUES(?,?,?)").run(reservationId,req.user.id,file.size);
 });
 let reserved=false, stored=false;
 try {
  reserve(); reserved=true;
  const { createReadStream } = await import("node:fs");
  await s3.send(new PutObjectCommand({Bucket:process.env.S3_BUCKET,Key:key,Body:createReadStream(file.path),ContentLength:file.size,ContentType:file.mimetype || "application/octet-stream",Metadata:{owner:req.user.id,fileid:id}}));
  stored=true;
  db.transaction(()=>{
   db.prepare("INSERT INTO files(id,user_id,object_key,original_name,mime_type,size_bytes) VALUES(?,?,?,?,?,?)")
    .run(id,req.user.id,key,safeName,file.mimetype||"application/octet-stream",file.size);
   db.prepare("DELETE FROM upload_reservations WHERE id=?").run(reservationId);
  })();
  reserved=false;
  res.status(201).json({id,name:safeName,sizeBytes:file.size,usedBytes:req.user.used_bytes+file.size,quotaBytes:QUOTA});
 } catch(e) {
  if(stored) await s3.send(new DeleteObjectCommand({Bucket:process.env.S3_BUCKET,Key:key})).catch(()=>{});
  if(reserved) db.transaction(()=>{
   db.prepare("DELETE FROM upload_reservations WHERE id=?").run(reservationId);
   db.prepare("UPDATE users SET used_bytes=MAX(0,used_bytes-?) WHERE id=?").run(file.size,req.user.id);
  })();
  if(e.message==="QUOTA_EXCEEDED") return res.status(413).json({error:"Storage quota exceeded",quotaBytes:QUOTA});
  console.error("Cloud upload failed",e.message);
  res.status(502).json({error:"Cloud upload failed"});
 } finally { await unlink(file.path).catch(()=>{}); }
});
app.get("/api/cloud/files/:id/download",auth,async(req,res)=>{
 const row=db.prepare("SELECT * FROM files WHERE id=? AND user_id=?").get(req.params.id,req.user.id);
 if(!row) return res.status(404).json({error:"File not found"});
 const url=await getSignedUrl(s3,new GetObjectCommand({Bucket:process.env.S3_BUCKET,Key:row.object_key,ResponseContentDisposition:`attachment; filename*=UTF-8''${encodeURIComponent(row.original_name)}`}),{expiresIn:120});
 res.json({url,expiresIn:120});
});
app.delete("/api/cloud/files/:id",auth,async(req,res)=>{
 const row=db.prepare("SELECT * FROM files WHERE id=? AND user_id=?").get(req.params.id,req.user.id);
 if(!row) return res.status(404).json({error:"File not found"});
 await s3.send(new DeleteObjectCommand({Bucket:process.env.S3_BUCKET,Key:row.object_key}));
 db.transaction(()=>{
  db.prepare("DELETE FROM files WHERE id=?").run(row.id);
  db.prepare("UPDATE users SET used_bytes=MAX(0,used_bytes-?) WHERE id=?").run(row.size_bytes,req.user.id);
 })();
 res.json({ok:true});
});
app.use((err,_req,res,_next)=>{
 if(err instanceof multer.MulterError) return res.status(err.code==="LIMIT_FILE_SIZE"?413:400).json({error:err.message});
 console.error("Unhandled API error",err.message);
 res.status(500).json({error:"Internal server error"});
});
app.listen(PORT,"0.0.0.0",()=>console.log(`Troll Store API listening on ${PORT}`));
