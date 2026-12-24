import { spawn } from "node:child_process";
import { mkdtemp, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import path from "node:path";
import { randomBytes } from "node:crypto";
import { createRequire } from "node:module";
const require = createRequire(import.meta.url);
const bcrypt = require("bcryptjs");
import { test } from "node:test";
import assert from "node:assert/strict";

test("auth, admin authorization, quota metadata and health endpoints", async (t) => {
  const dir = await mkdtemp(path.join(tmpdir(), "troll-store-api-"));
  const port = 18000 + Math.floor(Math.random() * 20000);
  const adminPassword = "A-long-admin-password-2026!";
  const adminHash = await bcrypt.hash(adminPassword, 4);
  const env = {
    ...process.env,
    NODE_ENV: "test",
    PORT: String(port),
    JWT_SECRET: randomBytes(48).toString("hex"),
    DATABASE_PATH: path.join(dir, "test.sqlite"),
    ADMIN_EMAIL: "admin@example.test",
    ADMIN_PASSWORD_HASH: adminHash,
    USER_STORAGE_QUOTA_BYTES: "107374182400",
    MAX_UPLOAD_BYTES: "1048576",
    S3_ENDPOINT: "http://127.0.0.1:9000",
    S3_REGION: "us-east-1",
    S3_BUCKET: "test-bucket",
    S3_ACCESS_KEY_ID: "test-access",
    S3_SECRET_ACCESS_KEY: "test-secret"
  };
  const child = spawn(process.execPath, ["src/server.js"], { cwd: process.cwd(), env, stdio: "ignore" });
  t.after(async () => {
    child.kill("SIGTERM");
    await rm(dir, { recursive: true, force: true });
  });
  const base = `http://127.0.0.1:${port}`;
  let healthy = false;
  for (let i = 0; i < 60; i++) {
    try {
      const response = await fetch(base + "/health");
      if (response.ok) { healthy = true; break; }
    } catch {}
    await new Promise(resolve => setTimeout(resolve, 250));
  }
  assert.equal(healthy, true, "API should start and answer health checks");

  for (const email of ["not-an-email", "user name@example.test", "user@example test", "user@@example.test"]) {
    const invalidEmail = await fetch(base + "/api/auth/register", {
      method: "POST", headers: { "content-type": "application/json" },
      body: JSON.stringify({ email, password: "A-long-user-password-2026!" })
    });
    assert.equal(invalidEmail.status, 400, `Invalid email should be rejected: ${email}`);
  }

  const registered = await fetch(base + "/api/auth/register", {
    method: "POST", headers: { "content-type": "application/json" },
    body: JSON.stringify({ email: "user@example.test", password: "A-long-user-password-2026!" })
  });
  assert.equal(registered.status, 201);
  const user = await registered.json();
  assert.equal(user.user.role, "user");
  assert.equal(user.quotaBytes, 107374182400);

  const forbidden = await fetch(base + "/api/admin/overview", {
    headers: { authorization: `Bearer ${user.token}` }
  });
  assert.equal(forbidden.status, 403);

  const adminLogin = await fetch(base + "/api/auth/login", {
    method: "POST", headers: { "content-type": "application/json" },
    body: JSON.stringify({ email: "admin@example.test", password: adminPassword })
  });
  assert.equal(adminLogin.status, 200);
  const admin = await adminLogin.json();
  assert.equal(admin.user.role, "admin");

  const overview = await fetch(base + "/api/admin/overview", {
    headers: { authorization: `Bearer ${admin.token}` }
  });
  assert.equal(overview.status, 200);
  const metrics = await overview.json();
  assert.equal(metrics.users, 2);
  assert.equal(metrics.licenses, 0);

  const issueLicense = await fetch(base + "/api/admin/licenses", {
    method: "POST", headers: { "content-type": "application/json", authorization: `Bearer ${admin.token}` },
    body: JSON.stringify({ durationDays: 365 })
  });
  assert.equal(issueLicense.status, 201);
  const license = await issueLicense.json();
  assert.match(license.code, /^TSVIP-/);
  const activate = await fetch(base + "/api/vip/activate", {
    method: "POST", headers: { "content-type": "application/json", authorization: `Bearer ${user.token}` },
    body: JSON.stringify({ code: license.code })
  });
  assert.equal(activate.status, 200);
  assert.equal((await activate.json()).active, true);

  const vipStatus = await fetch(base + "/api/vip/status", {
    headers: { authorization: `Bearer ${user.token}` }
  });
  assert.equal((await vipStatus.json()).active, true);

  const secondUserResponse = await fetch(base + "/api/auth/register", {
    method: "POST", headers: { "content-type": "application/json" },
    body: JSON.stringify({ email: "second@example.test", password: "Another-long-password-2026!" })
  });
  const secondUser = await secondUserResponse.json();
  const reuse = await fetch(base + "/api/vip/activate", {
    method: "POST", headers: { "content-type": "application/json", authorization: `Bearer ${secondUser.token}` },
    body: JSON.stringify({ code: license.code })
  });
  assert.equal(reuse.status, 409);

  // Admin-managed premium permission lifecycle: request, permanent grant, revoke, timed grant.
  const requestPermission = async () => fetch(base + "/api/vip/requests", {
    method: "POST", headers: { authorization: `Bearer ${user.token}` }
  });
  const permissionRequest = await requestPermission();
  assert.equal(permissionRequest.status, 201);
  const pending = await permissionRequest.json();
  const duplicateRequest = await requestPermission();
  assert.equal(duplicateRequest.status, 409);

  const nonAdminList = await fetch(base + "/api/admin/license-requests", {
    headers: { authorization: `Bearer ${user.token}` }
  });
  assert.equal(nonAdminList.status, 403);

  const adminRequests = await fetch(base + "/api/admin/license-requests", {
    headers: { authorization: `Bearer ${admin.token}` }
  });
  assert.equal(adminRequests.status, 200);
  assert.equal((await adminRequests.json()).requests[0].id, pending.id);

  const permanentGrant = await fetch(base + `/api/admin/license-requests/${pending.id}/approve`, {
    method: "POST",
    headers: { "content-type": "application/json", authorization: `Bearer ${admin.token}` },
    body: JSON.stringify({ mode: "permanent" })
  });
  assert.equal(permanentGrant.status, 201);
  const permanent = await permanentGrant.json();
  assert.equal(permanent.mode, "permanent");
  assert.equal(permanent.expiresAt, null);

  const permanentStatus = await fetch(base + "/api/vip/entitlement", {
    headers: { authorization: `Bearer ${user.token}` }
  });
  assert.equal((await permanentStatus.json()).active, true);

  const revoke = await fetch(base + `/api/admin/entitlements/${permanent.id}/revoke`, {
    method: "POST", headers: { authorization: `Bearer ${admin.token}` }
  });
  assert.equal(revoke.status, 200);
  const revokedStatus = await fetch(base + "/api/vip/entitlement", {
    headers: { authorization: `Bearer ${user.token}` }
  });
  assert.equal((await revokedStatus.json()).active, false);

  const timedRequestResponse = await requestPermission();
  assert.equal(timedRequestResponse.status, 201);
  const timedRequest = await timedRequestResponse.json();
  const timedGrant = await fetch(base + `/api/admin/license-requests/${timedRequest.id}/approve`, {
    method: "POST",
    headers: { "content-type": "application/json", authorization: `Bearer ${admin.token}` },
    body: JSON.stringify({ mode: "timed", durationDays: 30 })
  });
  assert.equal(timedGrant.status, 201);
  const timed = await timedGrant.json();
  assert.equal(timed.mode, "timed");
  assert.ok(Date.parse(timed.expiresAt) > Date.now());

  const invalidTimedRequestResponse = await requestPermission();
  assert.equal(invalidTimedRequestResponse.status, 409);
  const invalidTimed = await fetch(base + `/api/admin/license-requests/${timedRequest.id}/approve`, {
    method: "POST",
    headers: { "content-type": "application/json", authorization: `Bearer ${admin.token}` },
    body: JSON.stringify({ mode: "timed", durationDays: 0 })
  });
  assert.equal(invalidTimed.status, 400);

  const finalOverview = await fetch(base + "/api/admin/overview", {
    headers: { authorization: `Bearer ${admin.token}` }
  });
  const finalMetrics = await finalOverview.json();
  assert.equal(finalMetrics.users, 3);
  assert.equal(finalMetrics.licenses, 1);

  const files = await fetch(base + "/api/cloud/files", {
    headers: { authorization: `Bearer ${user.token}` }
  });
  assert.equal(files.status, 200);
  assert.deepEqual((await files.json()).files, []);
});
