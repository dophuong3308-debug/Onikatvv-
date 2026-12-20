import bcrypt from "bcryptjs";
const password = process.env.ADMIN_PASSWORD;
if (!password || password.length < 14) {
  console.error("Set ADMIN_PASSWORD to a value of at least 14 characters, then run this script.");
  process.exit(1);
}
console.log(await bcrypt.hash(password, 12));
