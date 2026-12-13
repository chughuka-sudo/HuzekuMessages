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
      DATABASE_URL: process.env.DATABASE_URL,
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

  const headers = {
    authorization: `Bearer ${registered.token}`,
    "content-type": "application/json",
  };
  const roomResponse = await fetch(`${baseUrl}/rooms`, {
    method: "POST",
    headers,
    body: JSON.stringify({ name: "Test room", max_members: 4 }),
  });
  assert.equal(roomResponse.status, 201);
  const room = await roomResponse.json();
  assert.match(room.room.room_code, /^\d+#\d+$/);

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
});
