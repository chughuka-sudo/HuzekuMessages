import { spawn } from "node:child_process";
import { test } from "node:test";
import assert from "node:assert/strict";
import { fileURLToPath } from "node:url";

const port = 18081;
const baseUrl = `http://127.0.0.1:${port}`;

async function waitForHealth() {
  for (let attempt = 0; attempt < 30; attempt += 1) {
    try {
      const response = await fetch(`${baseUrl}/health`);
      if (response.ok) return;
    } catch {
      // Server is still starting.
    }
    await new Promise((resolve) => setTimeout(resolve, 100));
  }
  throw new Error("Server did not become healthy.");
}

test("registration, room creation, membership and message history work", async (t) => {
  const server = spawn(process.execPath, ["src/index.js"], {
    cwd: fileURLToPath(new URL("..", import.meta.url)),
    env: {
      ...process.env,
      PORT: String(port),
      JWT_SECRET: "test-only-secret-with-at-least-32-characters",
      DB_HOST: process.env.DB_HOST,
      DB_PORT: process.env.DB_PORT,
      DB_USER: process.env.DB_USER,
      DB_PASSWORD: process.env.DB_PASSWORD,
      DB_NAME: process.env.DB_NAME,
      CORS_ORIGIN: "http://localhost",
    },
    stdio: ["ignore", "pipe", "pipe"],
  });

  t.after(() => server.kill("SIGTERM"));
  await waitForHealth();

  const suffix = `${process.pid}_${Date.now()}`;
  const register = await fetch(`${baseUrl}/auth/register`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({
      username: `test_${suffix}`.slice(0, 32),
      password: "TestPassword123!",
    }),
  });
  assert.equal(register.status, 201);
  const registered = await register.json();
  assert.ok(registered.token);

  const login = await fetch(`${baseUrl}/auth/login`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({
      username: `test_${suffix}`.slice(0, 32),
      password: "TestPassword123!",
    }),
  });
  assert.equal(login.status, 200);
  assert.ok((await login.json()).token);

  const headers = {
    authorization: `Bearer ${registered.token}`,
    "content-type": "application/json",
  };
  const profileResponse = await fetch(`${baseUrl}/me`, { headers });
  assert.equal(profileResponse.status, 200);

  const roomResponse = await fetch(`${baseUrl}/rooms`, {
    method: "POST",
    headers,
    body: JSON.stringify({
      name: "Test room",
      max_members: 2,
      password: "room-password",
    }),
  });
  assert.equal(roomResponse.status, 201);
  const room = await roomResponse.json();
  assert.match(room.room.room_code, /^\d+#\d+$/);

  const secondUsername = `other_${suffix}`.slice(0, 32);
  const secondRegister = await fetch(`${baseUrl}/auth/register`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({
      username: secondUsername,
      password: "OtherPassword123!",
    }),
  });
  assert.equal(secondRegister.status, 201);
  const secondUser = await secondRegister.json();
  const secondHeaders = {
    authorization: `Bearer ${secondUser.token}`,
    "content-type": "application/json",
  };
  const encodedRoomCode = encodeURIComponent(room.room.room_code);
  const deniedJoin = await fetch(`${baseUrl}/rooms/${encodedRoomCode}/join`, {
    method: "POST",
    headers: secondHeaders,
    body: JSON.stringify({ password: "wrong-password" }),
  });
  assert.equal(deniedJoin.status, 403, await deniedJoin.text());
  const joined = await fetch(`${baseUrl}/rooms/${encodedRoomCode}/join`, {
    method: "POST",
    headers: secondHeaders,
    body: JSON.stringify({ password: "room-password" }),
  });
  assert.equal(joined.status, 200);

  const thirdRegister = await fetch(`${baseUrl}/auth/register`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({
      username: `third_${suffix}`.slice(0, 32),
      password: "ThirdPassword123!",
    }),
  });
  assert.equal(thirdRegister.status, 201);
  const thirdUser = await thirdRegister.json();
  const fullRoomResponse = await fetch(`${baseUrl}/rooms/${encodedRoomCode}/join`, {
    method: "POST",
    headers: {
      authorization: `Bearer ${thirdUser.token}`,
      "content-type": "application/json",
    },
    body: JSON.stringify({ password: "room-password" }),
  });
  assert.equal(fullRoomResponse.status, 409);

  const messageResponse = await fetch(`${baseUrl}/rooms/${room.room.id}/messages`, {
    method: "POST",
    headers,
    body: JSON.stringify({ text: "Integration hello" }),
  });
  assert.equal(messageResponse.status, 201);

  const historyResponse = await fetch(`${baseUrl}/rooms/${room.room.id}/messages`, { headers });
  assert.equal(historyResponse.status, 200);
  const history = await historyResponse.json();
  assert.equal(history.messages.at(-1).text, "Integration hello");

  const outsiderRead = await fetch(
    `${baseUrl}/rooms/${room.room.id}/messages`,
    { headers: { authorization: `Bearer ${thirdUser.token}` } },
  );
  assert.equal(outsiderRead.status, 403);
});
