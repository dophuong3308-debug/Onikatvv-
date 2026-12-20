import bcrypt from "bcryptjs";
const password = process.argv[2];
if (!password || password.length < 14) {
  console.error("Provide an admin password of at least 14 characters.");
  process.exit(1);
}
console.log(await bcrypt.hash(password, 12));
