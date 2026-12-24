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
import { mkdir, unlink, stat } from "node:fs/promises";
import { createGzip, createGunzip } from "node:zlib";
import { pipeline } from "node:stream/promises";
import path from "node:path";
import { S3Client, PutObjectCommand, GetObjectCommand, DeleteObjectCommand } from "@aws-sdk/client-s3";
import { getSignedUrl } from "@aws-sdk/s3-request-presigner";
import { OAuth2Client } from "google-auth-library";
import { createRemoteJWKSet, jwtVerify } from "jose";
import nodemailer from "nodemailer";

const required = ["JWT_SECRET","ADMIN_EMAIL","ADMIN_PASSWORD_HASH","S3_ENDPOINT","S3_BUCKET","S3_ACCESS_KEY_ID","S3_SECRET_ACCESS_KEY"];
for (const key of required) if (!process.env[key]) throw new Error(`Missing required environment variable: ${key}`);
if (process.env.JWT_SECRET.length < 32) throw new Error("JWT_SECRET must contain at least 32 characters.");
if (!/^\$2[aby]\$/.test(process.env.ADMIN_PASSWORD_HASH)) throw new Error("ADMIN_PASSWORD_HASH must be a bcrypt hash; generate it with the password-hash script.");
const PORT = Number(process.env.PORT || 8080);
const QUOTA = Number(process.env.USER_STORAGE_QUOTA_BYTES || 99999000000);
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
 size_bytes INTEGER NOT NULL, object_bytes INTEGER NOT NULL DEFAULT 0,
 compression TEXT NOT NULL DEFAULT "none", created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX IF NOT EXISTS files_user_idx ON files(user_id, created_at DESC);
CREATE TABLE IF NOT EXISTS licenses (
 id TEXT PRIMARY KEY, code_hash TEXT NOT NULL UNIQUE, plan TEXT NOT NULL,
 status TEXT NOT NULL DEFAULT 'active', user_id TEXT REFERENCES users(id),
 expires_at TEXT NOT NULL, created_by TEXT NOT NULL REFERENCES users(id),
 created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX IF NOT EXISTS licenses_user_idx ON licenses(user_id, expires_at);
CREATE TABLE IF NOT EXISTS license_requests (
 id TEXT PRIMARY KEY, user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
 status TEXT NOT NULL DEFAULT 'pending' CHECK(status IN ('pending','approved','rejected')),
 created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP, reviewed_at TEXT,
 reviewed_by TEXT REFERENCES users(id), note TEXT
);
CREATE INDEX IF NOT EXISTS license_requests_status_idx ON license_requests(status, created_at);
CREATE TABLE IF NOT EXISTS entitlements (
 id TEXT PRIMARY KEY, user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
 request_id TEXT REFERENCES license_requests(id), mode TEXT NOT NULL CHECK(mode IN ('permanent','timed')),
 status TEXT NOT NULL DEFAULT 'active' CHECK(status IN ('active','revoked')),
 granted_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP, expires_at TEXT,
 revoked_at TEXT, revoked_by TEXT REFERENCES users(id),
 CHECK((mode='permanent' AND expires_at IS NULL) OR (mode='timed' AND expires_at IS NOT NULL))
);
CREATE INDEX IF NOT EXISTS entitlements_user_idx ON entitlements(user_id, status, expires_at);
CREATE TABLE IF NOT EXISTS upload_reservations (
 id TEXT PRIMARY KEY, user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
 reserved_bytes INTEGER NOT NULL, created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE TABLE IF NOT EXISTS password_resets (
 id TEXT PRIMARY KEY, user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
 token_hash TEXT NOT NULL UNIQUE, expires_at TEXT NOT NULL, created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX IF NOT EXISTS password_resets_user_idx ON password_resets(user_id);
`);
const fileColumns = new Set(db.prepare("PRAGMA table_info(files)").all().map(column => column.name));
if (!fileColumns.has("object_bytes")) db.exec("ALTER TABLE files ADD COLUMN object_bytes INTEGER NOT NULL DEFAULT 0");
if (!fileColumns.has("compression")) db.exec('ALTER TABLE files ADD COLUMN compression TEXT NOT NULL DEFAULT "none"');
db.exec("UPDATE files SET object_bytes=size_bytes WHERE object_bytes=0 AND size_bytes>0");
// Social identity columns are added without changing existing email/password accounts.
const userColumns = new Set(db.prepare("PRAGMA table_info(users)").all().map(column => column.name));
for (const [name, definition] of [
 ["google_sub", "TEXT"],
 ["apple_sub", "TEXT"],
 ["email_verified", "INTEGER NOT NULL DEFAULT 0"]
]) {
 if (!userColumns.has(name)) db.exec(`ALTER TABLE users ADD COLUMN ${name} ${definition}`);
}
db.exec("CREATE UNIQUE INDEX IF NOT EXISTS users_google_sub_unique ON users(google_sub) WHERE google_sub IS NOT NULL");
db.exec("CREATE UNIQUE INDEX IF NOT EXISTS users_apple_sub_unique ON users(apple_sub) WHERE apple_sub IS NOT NULL");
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

const mailer = process.env.SMTP_HOST ? nodemailer.createTransport({
 host: process.env.SMTP_HOST, port: Number(process.env.SMTP_PORT || 587),
 secure: process.env.SMTP_SECURE === "true",
 auth: process.env.SMTP_USER ? { user: process.env.SMTP_USER, pass: process.env.SMTP_PASS || "" } : undefined
}) : null;
app.post("/api/auth/password-reset/request",rateLimit({windowMs:3600000,limit:5}),async(req,res)=>{
 const email=String(req.body?.email||"").trim().toLowerCase();
 if(!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || email.length>254) return res.status(400).json({error:"Valid email required"});
 if(!mailer || !process.env.SMTP_FROM || !process.env.PASSWORD_RESET_URL) return res.status(503).json({error:"Password reset email is not configured on the server"});
 const user=db.prepare("SELECT id,email FROM users WHERE email=?").get(email);
 if(user) {
  const token=randomBytes(32).toString("base64url");
  const tokenHash=createHash("sha256").update(token).digest("hex");
  const expiresAt=new Date(Date.now()+30*60*1000).toISOString();
  db.prepare("DELETE FROM password_resets WHERE user_id=?").run(user.id);
  db.prepare("INSERT INTO password_resets(id,user_id,token_hash,expires_at) VALUES(?,?,?,?)").run(randomUUID(),user.id,tokenHash,expiresAt);
  const url=new URL(process.env.PASSWORD_RESET_URL);
  url.searchParams.set("token",token);
  try { await mailer.sendMail({from:process.env.SMTP_FROM,to:user.email,subject:"Đặt lại mật khẩu Troll Store VIP",text:"Mở liên kết sau trong 30 phút để đặt lại mật khẩu: "+url.toString()}); }
  catch(error) { db.prepare("DELETE FROM password_resets WHERE user_id=?").run(user.id); throw error; }
 }
 res.json({message:"Nếu tài khoản tồn tại, hướng dẫn đặt lại mật khẩu sẽ được gửi qua email."});
});
app.post("/api/auth/password-reset/confirm",rateLimit({windowMs:900000,limit:8}),async(req,res)=>{
 const token=String(req.body?.token||""), password=String(req.body?.password||"");
 if(token.length<32 || token.length>256) return res.status(400).json({error:"Reset token is invalid or expired"});
 if(password.length<12 || password.length>128) return res.status(400).json({error:"Password must be 12–128 characters"});
 const tokenHash=createHash("sha256").update(token).digest("hex");
 const reset=db.prepare("SELECT id,user_id FROM password_resets WHERE token_hash=? AND expires_at>?").get(tokenHash,new Date().toISOString());
 if(!reset) return res.status(400).json({error:"Reset token is invalid or expired"});
 const hash=await bcrypt.hash(password,12);
 db.transaction(()=>{ db.prepare("UPDATE users SET password_hash=? WHERE id=?").run(hash,reset.user_id); db.prepare("DELETE FROM password_resets WHERE user_id=?").run(reset.user_id); })();
 res.json({message:"Password has been reset. Sign in with your new password."});
});

// Google and Apple sign-in verify provider-issued ID tokens on the server.
// Configure the exact OAuth client IDs used by the iOS app in the server environment.
const googleClient = new OAuth2Client();
const appleKeys = createRemoteJWKSet(new URL("https://appleid.apple.com/auth/keys"));
function oauthConfig(res, key) {
 const values = String(process.env[key] || "").split(",").map(value => value.trim()).filter(Boolean);
 if (!values.length) { res.status(503).json({error:`${key} is not configured on the server`}); return null; }
 return values;
}
async function socialAccount({ provider, subject, email, emailVerified }) {
 if (!subject) {
  const error = new Error("The provider identity is missing.");
  error.status = 403;
  throw error;
 }
 const column = provider === "google" ? "google_sub" : "apple_sub";
 const bySubject = db.prepare(`SELECT * FROM users WHERE ${column}=?`).get(subject);
 // Apple may omit the email claim after the first authorization. A previously
 // linked, verified subject remains sufficient to identify the same account.
 if (bySubject && !email) return bySubject;
 if (!email || !emailVerified) {
  const error = new Error("The provider must return a verified email address for first-time linking.");
  error.status = 403;
  throw error;
 }
 const normalizedEmail = email.trim().toLowerCase();
 if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(normalizedEmail) || normalizedEmail.length > 254) {
  const error = new Error("Provider returned an invalid email address.");
  error.status = 400;
  throw error;
 }
 if (bySubject) {
  if (bySubject.email !== normalizedEmail) {
   const error = new Error("This provider identity is already linked to another email.");
   error.status = 409;
   throw error;
  }
  return bySubject;
 }
 const byEmail = db.prepare("SELECT * FROM users WHERE email=?").get(normalizedEmail);
 if (byEmail) {
  if (byEmail.email_verified !== 1 && byEmail.password_hash) {
   const error = new Error("An account with this email already exists. Sign in with its existing method before linking a provider.");
   error.status = 409;
   throw error;
  }
  db.prepare(`UPDATE users SET ${column}=?, email_verified=1 WHERE id=?`).run(subject,byEmail.id);
  return db.prepare("SELECT * FROM users WHERE id=?").get(byEmail.id);
 }
 const id=randomUUID();
 const randomPassword=await bcrypt.hash(randomBytes(48).toString("base64url"),12);
 db.prepare(`INSERT INTO users(id,email,password_hash,${column},email_verified) VALUES(?,?,?,?,1)`)
  .run(id,normalizedEmail,randomPassword,subject);
 return db.prepare("SELECT * FROM users WHERE id=?").get(id);
}
function socialResponse(res,user) {
 return res.json({
  token:issueToken(user),
  user:{id:user.id,email:user.email,role:user.role,used_bytes:user.used_bytes},
  quotaBytes:QUOTA
 });
}
app.post("/api/auth/google",rateLimit({windowMs:900000,limit:20}),async(req,res)=>{
 try {
  const clientIds=oauthConfig(res,"GOOGLE_CLIENT_IDS");
  if(!clientIds) return;
  const idToken=String(req.body?.idToken||"");
  if(!idToken || idToken.length>10000) return res.status(400).json({error:"Google ID token is required"});
  const ticket=await googleClient.verifyIdToken({idToken,audience:clientIds});
  const payload=ticket.getPayload();
  if(!payload || payload.email_verified!==true) return res.status(403).json({error:"Google email must be verified"});
  const user=await socialAccount({provider:"google",subject:payload.sub,email:payload.email,emailVerified:true});
  socialResponse(res,user);
 } catch(e) {
  res.status(e.status||401).json({error:e.status?e.message:"Google sign-in token is invalid or expired"});
 }
});
app.post("/api/auth/apple",rateLimit({windowMs:900000,limit:20}),async(req,res)=>{
 try {
  const clientIds=oauthConfig(res,"APPLE_CLIENT_IDS");
  if(!clientIds) return;
  const idToken=String(req.body?.idToken||"");
  if(!idToken || idToken.length>10000) return res.status(400).json({error:"Apple identity token is required"});
  const {payload}=await jwtVerify(idToken,appleKeys,{issuer:"https://appleid.apple.com",audience:clientIds});
  const verified=payload.email_verified===true || payload.email_verified==="true";
  const user=await socialAccount({provider:"apple",subject:payload.sub,email:payload.email,emailVerified:verified});
  socialResponse(res,user);
 } catch(e) {
  res.status(e.status||401).json({error:e.status?e.message:"Apple sign-in token is invalid or expired"});
 }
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
// Public users can request premium access. Admin approval is always server-authorized.
app.post("/api/vip/requests",auth,rateLimit({windowMs:3600000,limit:5}),(req,res)=>{
 const existing=db.prepare("SELECT id FROM license_requests WHERE user_id=? AND status='pending'").get(req.user.id);
 if(existing) return res.status(409).json({error:"A permission request is already pending",requestId:existing.id});
 const active=db.prepare("SELECT id FROM entitlements WHERE user_id=? AND status='active' AND (expires_at IS NULL OR expires_at>?)").get(req.user.id,new Date().toISOString());
 if(active) return res.status(409).json({error:"Premium permission is already active",entitlementId:active.id});
 const id=randomUUID();
 db.prepare("INSERT INTO license_requests(id,user_id) VALUES(?,?)").run(id,req.user.id);
 res.status(201).json({id,status:"pending"});
});
app.get("/api/vip/requests/me",auth,(req,res)=>{
 const requests=db.prepare("SELECT id,status,created_at,reviewed_at,note FROM license_requests WHERE user_id=? ORDER BY created_at DESC LIMIT 50").all(req.user.id);
 res.json({requests});
});
app.get("/api/vip/entitlement",auth,(req,res)=>{
 const now=new Date().toISOString();
 const entitlement=db.prepare("SELECT id,mode,status,granted_at,expires_at,revoked_at FROM entitlements WHERE user_id=? ORDER BY granted_at DESC LIMIT 1").get(req.user.id);
 const active=entitlement && entitlement.status==="active" && (!entitlement.expires_at || entitlement.expires_at>now);
 res.json({active:Boolean(active),entitlement:entitlement||null});
});
app.get("/api/admin/license-requests",auth,adminOnly,(_req,res)=>{
 const requests=db.prepare("SELECT r.id,r.status,r.created_at,r.reviewed_at,r.note,u.id AS user_id,u.email FROM license_requests r JOIN users u ON u.id=r.user_id ORDER BY CASE r.status WHEN 'pending' THEN 0 ELSE 1 END,r.created_at DESC LIMIT 250").all();
 res.json({requests});
});
app.post("/api/admin/license-requests/:id/approve",auth,adminOnly,(req,res)=>{
 const mode=String(req.body?.mode||"");
 const durationDays=Number(req.body?.durationDays);
 if(mode!=="permanent" && mode!=="timed") return res.status(400).json({error:"mode must be permanent or timed"});
 if(mode==="timed" && (!Number.isInteger(durationDays) || durationDays<1 || durationDays>36500)) return res.status(400).json({error:"durationDays must be between 1 and 36500"});
 const request=db.prepare("SELECT * FROM license_requests WHERE id=?").get(req.params.id);
 if(!request || request.status!=="pending") return res.status(404).json({error:"Pending request not found"});
 const id=randomUUID();
 const expiresAt=mode==="permanent"?null:new Date(Date.now()+durationDays*86400000).toISOString();
 db.transaction(()=>{
  db.prepare("UPDATE license_requests SET status='approved',reviewed_at=CURRENT_TIMESTAMP,reviewed_by=? WHERE id=?").run(req.user.id,request.id);
  db.prepare("UPDATE entitlements SET status='revoked',revoked_at=CURRENT_TIMESTAMP,revoked_by=? WHERE user_id=? AND status='active'").run(req.user.id,request.user_id);
  db.prepare("INSERT INTO entitlements(id,user_id,request_id,mode,expires_at) VALUES(?,?,?,?,?)").run(id,request.user_id,request.id,mode,expiresAt);
 })();
 res.status(201).json({id,userId:request.user_id,mode,status:"active",expiresAt});
});
app.post("/api/admin/license-requests/:id/reject",auth,adminOnly,(req,res)=>{
 const result=db.prepare("UPDATE license_requests SET status='rejected',reviewed_at=CURRENT_TIMESTAMP,reviewed_by=?,note=? WHERE id=? AND status='pending'").run(req.user.id,String(req.body?.note||"").slice(0,500)||null,req.params.id);
 if(!result.changes) return res.status(404).json({error:"Pending request not found"});
 res.json({ok:true,status:"rejected"});
});
app.get("/api/admin/entitlements",auth,adminOnly,(_req,res)=>{
 const entitlements=db.prepare("SELECT e.id,e.user_id,u.email,e.mode,e.status,e.granted_at,e.expires_at,e.revoked_at FROM entitlements e JOIN users u ON u.id=e.user_id ORDER BY e.granted_at DESC LIMIT 500").all();
 res.json({entitlements});
});
app.post("/api/admin/entitlements/:id/revoke",auth,adminOnly,(req,res)=>{
 const result=db.prepare("UPDATE entitlements SET status='revoked',revoked_at=CURRENT_TIMESTAMP,revoked_by=? WHERE id=? AND status='active'").run(req.user.id,req.params.id);
 if(!result.changes) return res.status(404).json({error:"Active entitlement not found"});
 res.json({ok:true,status:"revoked"});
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
 const file=req.file, id=randomUUID(), key="users/"+req.user.id+"/"+id+".gz";
 const safeName=path.basename(file.originalname).replace(/[\\/\r\n"]/g,"_").slice(0,240) || "upload.bin";
 const reservationId=randomUUID();
 const compressedPath=path.join(DATA_DIR,"tmp","compressed-"+id+".gz");
 const reserve=db.transaction(()=>{
  const current=db.prepare("SELECT used_bytes FROM users WHERE id=?").get(req.user.id);
  if (!current || current.used_bytes + file.size > QUOTA) throw new Error("QUOTA_EXCEEDED");
  db.prepare("UPDATE users SET used_bytes=used_bytes+? WHERE id=?").run(file.size,req.user.id);
  db.prepare("INSERT INTO upload_reservations(id,user_id,reserved_bytes) VALUES(?,?,?)").run(reservationId,req.user.id,file.size);
 });
 let reserved=false, stored=false;
 try {
  reserve(); reserved=true;
  const { createReadStream, createWriteStream } = await import("node:fs");
  await pipeline(createReadStream(file.path),createGzip({level:6}),createWriteStream(compressedPath));
  const compressedStats=await stat(compressedPath);
  await s3.send(new PutObjectCommand({Bucket:process.env.S3_BUCKET,Key:key,Body:createReadStream(compressedPath),ContentLength:compressedStats.size,ContentType:"application/gzip",Metadata:{owner:req.user.id,fileid:id,originalsize:String(file.size)}}));
  stored=true;
  db.transaction(()=>{
   db.prepare('INSERT INTO files(id,user_id,object_key,original_name,mime_type,size_bytes,object_bytes,compression) VALUES(?,?,?,?,?,?,?,"gzip")')
    .run(id,req.user.id,key,safeName,file.mimetype||"application/octet-stream",file.size,compressedStats.size);
   db.prepare("DELETE FROM upload_reservations WHERE id=?").run(reservationId);
  })();
  reserved=false;
  res.status(201).json({id,name:safeName,sizeBytes:file.size,objectBytes:compressedStats.size,compression:"gzip",usedBytes:req.user.used_bytes+file.size,quotaBytes:QUOTA});
 } catch(e) {
  if(stored) await s3.send(new DeleteObjectCommand({Bucket:process.env.S3_BUCKET,Key:key})).catch(()=>{});
  if(reserved) db.transaction(()=>{
   db.prepare("DELETE FROM upload_reservations WHERE id=?").run(reservationId);
   db.prepare("UPDATE users SET used_bytes=MAX(0,used_bytes-?) WHERE id=?").run(file.size,req.user.id);
  })();
  if(e.message==="QUOTA_EXCEEDED") return res.status(413).json({error:"Storage quota exceeded",quotaBytes:QUOTA});
  console.error("Cloud upload failed",e.message);
  res.status(502).json({error:"Cloud upload failed"});
 } finally {
  await unlink(file.path).catch(()=>{});
  await unlink(compressedPath).catch(()=>{});
 }
});
app.get("/api/cloud/files/:id/download",auth,async(req,res)=>{
 const row=db.prepare("SELECT * FROM files WHERE id=? AND user_id=?").get(req.params.id,req.user.id);
 if(!row) return res.status(404).json({error:"File not found"});
 const url=await getSignedUrl(s3,new GetObjectCommand({Bucket:process.env.S3_BUCKET,Key:row.object_key,ResponseContentDisposition:`attachment; filename*=UTF-8''${encodeURIComponent(row.original_name)}`}),{expiresIn:120});
 res.json({url,expiresIn:120});
});
app.get("/api/cloud/files/:id/restore",auth,async(req,res)=>{
 const row=db.prepare("SELECT * FROM files WHERE id=? AND user_id=?").get(req.params.id,req.user.id);
 if(!row) return res.status(404).json({error:"File not found"});
 try {
  const object=await s3.send(new GetObjectCommand({Bucket:process.env.S3_BUCKET,Key:row.object_key}));
  if(!object.Body) return res.status(502).json({error:"Stored backup is empty"});
  res.setHeader("Content-Type",row.mime_type||"application/octet-stream");
  res.setHeader("Content-Disposition","attachment; filename*=UTF-8''"+encodeURIComponent(row.original_name));
  res.setHeader("Cache-Control","no-store");
  if(row.compression==="gzip") await pipeline(object.Body,createGunzip(),res);
  else await pipeline(object.Body,res);
 } catch(error) {
  console.error("Cloud restore failed",error.message);
  if(!res.headersSent) res.status(502).json({error:"Cloud restore failed"});
  else res.destroy(error);
 }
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
