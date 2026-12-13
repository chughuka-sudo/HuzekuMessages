import "dotenv/config";
import Fastify from "fastify";
import cors from "@fastify/cors";
import rateLimit from "@fastify/rate-limit";
import websocket from "@fastify/websocket";
import argon2 from "argon2";
import jwt from "jsonwebtoken";
import { z } from "zod";
import { pool } from "./db.js";

const port = Number(process.env.PORT ?? 8080);
const jwtSecret = process.env.JWT_SECRET;

if (!jwtSecret || jwtSecret === "replace-with-a-long-random-secret") {
  throw new Error("JWT_SECRET must be set to a strong random value.");
}

const app = Fastify({ logger: true });
const allowedOrigins = process.env.CORS_ORIGIN
  ?.split(",")
  .map((origin) => origin.trim())
  .filter(Boolean);
await app.register(cors, {
  origin: allowedOrigins?.length ? allowedOrigins : false,
});
await app.register(rateLimit, {
  global: true,
  max: 120,
  timeWindow: "1 minute",
});
await app.register(websocket);

const usernameSchema = z.string().trim().min(3).max(32).regex(/^[A-Za-zА-Яа-я0-9_.-]+$/u);
const passwordSchema = z.string().min(8).max(128);

function authHeader(request) {
  const value = request.headers.authorization;
  if (!value?.startsWith("Bearer ")) return null;
  return value.slice(7);
}

async function authenticate(request, reply) {
  const token = authHeader(request);
  if (!token) {
    reply.code(401).send({ error: "Authentication required." });
    return null;
  }
  try {
    const payload = jwt.verify(token, jwtSecret);
    return payload;
  } catch {
    reply.code(401).send({ error: "Session is invalid or expired." });
    return null;
  }
}

app.get("/health", async (request, reply) => {
  try {
    await pool.query("SELECT 1");
    return { status: "ok" };
  } catch (error) {
    request.log.error({ err: error }, "Database readiness check failed");
    return reply.code(503).send({ status: "unavailable" });
  }
});

app.post("/auth/register", {
  config: {
    rateLimit: { max: 10, timeWindow: "10 minutes" },
  },
}, async (request, reply) => {
  const parsed = z.object({
    username: usernameSchema,
    password: passwordSchema,
  }).safeParse(request.body);
  if (!parsed.success) {
    return reply.code(400).send({ error: "Invalid username or password.", details: parsed.error.flatten() });
  }

  const { username, password } = parsed.data;
  const passwordHash = await argon2.hash(password, { type: argon2.argon2id });
  try {
    const result = await pool.query(
      "INSERT INTO users(username, password_hash) VALUES ($1, $2) RETURNING id, username, avatar_url, created_at",
      [username, passwordHash],
    );
    const user = result.rows[0];
    const token = jwt.sign({ sub: String(user.id), username: user.username }, jwtSecret, { expiresIn: "30d" });
    return reply.code(201).send({ token, user });
  } catch (error) {
    if (error.code === "23505") {
      return reply.code(409).send({ error: "Username is already taken." });
    }
    throw error;
  }
});

app.post("/auth/login", {
  config: {
    rateLimit: { max: 10, timeWindow: "10 minutes" },
  },
}, async (request, reply) => {
  const parsed = z.object({
    username: usernameSchema,
    password: z.string().min(1).max(128),
  }).safeParse(request.body);
  if (!parsed.success) {
    return reply.code(400).send({ error: "Invalid username or password." });
  }

  const { username, password } = parsed.data;
  const result = await pool.query(
    "SELECT id, username, password_hash, avatar_url, created_at FROM users WHERE username = $1",
    [username],
  );
  const user = result.rows[0];
  if (!user || !(await argon2.verify(user.password_hash, password))) {
    return reply.code(401).send({ error: "Incorrect username or password." });
  }
  const token = jwt.sign({ sub: String(user.id), username: user.username }, jwtSecret, { expiresIn: "30d" });
  return {
    token,
    user: {
      id: user.id,
      username: user.username,
      avatar_url: user.avatar_url,
      created_at: user.created_at,
    },
  };
});

app.get("/me", async (request, reply) => {
  const payload = await authenticate(request, reply);
  if (!payload) return;
  const result = await pool.query(
    "SELECT id, username, avatar_url, created_at FROM users WHERE id = $1",
    [payload.sub],
  );
  if (!result.rows[0]) return reply.code(404).send({ error: "User not found." });
  return { user: result.rows[0] };
});

app.patch("/me", async (request, reply) => {
  const payload = await authenticate(request, reply);
  if (!payload) return;
  const parsed = z.object({
    username: usernameSchema.optional(),
  }).safeParse(request.body);
  if (!parsed.success) {
    return reply.code(400).send({ error: "Invalid profile data.", details: parsed.error.flatten() });
  }
  try {
    const result = await pool.query(
      "UPDATE users SET username = COALESCE($1, username) WHERE id = $2 RETURNING id, username, avatar_url, created_at",
      [parsed.data.username ?? null, payload.sub],
    );
    return { user: result.rows[0] };
  } catch (error) {
    if (error.code === "23505") return reply.code(409).send({ error: "Username is already taken." });
    throw error;
  }
});

app.post("/rooms", async (request, reply) => {
  const payload = await authenticate(request, reply);
  if (!payload) return;
  const parsed = z.object({
    name: z.string().trim().min(1).max(80),
    max_members: z.number().int().min(2).max(30),
    password: z.string().min(4).max(128).optional(),
  }).safeParse(request.body);
  if (!parsed.success) {
    return reply.code(400).send({ error: "Invalid room data.", details: parsed.error.flatten() });
  }

  const client = await pool.connect();
  try {
    await client.query("BEGIN");
    const numberResult = await client.query(
      "SELECT COALESCE(MAX(creation_number), 0) + 1 AS next_number FROM rooms WHERE owner_id = $1",
      [payload.sub],
    );
    const creationNumber = numberResult.rows[0].next_number;
    const roomCode = `${payload.sub}#${creationNumber}`;
    const passwordHash = parsed.data.password ? await argon2.hash(parsed.data.password) : null;
    const roomResult = await client.query(
      `INSERT INTO rooms(room_code, owner_id, name, password_hash, max_members, creation_number)
       VALUES ($1, $2, $3, $4, $5, $6)
       RETURNING id, room_code, owner_id, name, max_members, created_at`,
      [roomCode, payload.sub, parsed.data.name, passwordHash, parsed.data.max_members, creationNumber],
    );
    await client.query(
      "INSERT INTO room_members(room_id, user_id, role) VALUES ($1, $2, 'owner')",
      [roomResult.rows[0].id, payload.sub],
    );
    await client.query("COMMIT");
    return reply.code(201).send({ room: roomResult.rows[0] });
  } catch (error) {
    await client.query("ROLLBACK");
    throw error;
  } finally {
    client.release();
  }
});

app.get("/rooms", async (request, reply) => {
  const payload = await authenticate(request, reply);
  if (!payload) return;
  const result = await pool.query(
    `SELECT r.id, r.room_code, r.owner_id, r.name, r.max_members, r.created_at
     FROM rooms r
     JOIN room_members m ON m.room_id = r.id
     WHERE m.user_id = $1
     ORDER BY r.created_at DESC`,
    [payload.sub],
  );
  return { rooms: result.rows };
});

app.get("/rooms/:roomId/members", async (request, reply) => {
  const payload = await authenticate(request, reply);
  if (!payload) return;
  const member = await pool.query(
    "SELECT 1 FROM room_members WHERE room_id = $1 AND user_id = $2",
    [request.params.roomId, payload.sub],
  );
  if (!member.rows[0]) return reply.code(403).send({ error: "You are not a member of this room." });
  const result = await pool.query(
    `SELECT u.id, u.username, u.avatar_url, u.created_at, rm.role, rm.joined_at
     FROM room_members rm
     JOIN users u ON u.id = rm.user_id
     WHERE rm.room_id = $1
     ORDER BY rm.joined_at ASC`,
    [request.params.roomId],
  );
  return { members: result.rows };
});

app.delete("/rooms/:roomId/membership", async (request, reply) => {
  const payload = await authenticate(request, reply);
  if (!payload) return;
  const roomResult = await pool.query(
    "SELECT owner_id FROM rooms WHERE id = $1",
    [request.params.roomId],
  );
  if (!roomResult.rows[0]) return reply.code(404).send({ error: "Room not found." });
  if (String(roomResult.rows[0].owner_id) === String(payload.sub)) {
    return reply.code(409).send({ error: "Owner must delete the room instead of leaving it." });
  }
  await pool.query(
    "DELETE FROM room_members WHERE room_id = $1 AND user_id = $2",
    [request.params.roomId, payload.sub],
  );
  return reply.code(204).send();
});

app.post("/rooms/:code/join", async (request, reply) => {
  const payload = await authenticate(request, reply);
  if (!payload) return;
  const parsed = z.object({ password: z.string().optional() }).safeParse(request.body ?? {});
  if (!parsed.success) return reply.code(400).send({ error: "Invalid password." });

  const roomResult = await pool.query(
    "SELECT id, room_code, owner_id, name, password_hash, max_members FROM rooms WHERE room_code = $1",
    [request.params.code],
  );
  const room = roomResult.rows[0];
  if (!room) return reply.code(404).send({ error: "Room not found." });
  if (room.password_hash) {
    if (!parsed.data.password || !(await argon2.verify(room.password_hash, parsed.data.password))) {
      return reply.code(403).send({ error: "Incorrect room password." });
    }
  }

  const countResult = await pool.query(
    "SELECT COUNT(*)::int AS count FROM room_members WHERE room_id = $1",
    [room.id],
  );
  const memberCount = countResult.rows[0].count;
  const existing = await pool.query(
    "SELECT 1 FROM room_members WHERE room_id = $1 AND user_id = $2",
    [room.id, payload.sub],
  );
  if (!existing.rows[0] && memberCount >= room.max_members) {
    return reply.code(409).send({ error: "Room is full." });
  }
  await pool.query(
    "INSERT INTO room_members(room_id, user_id, role) VALUES ($1, $2, 'member') ON CONFLICT(room_id, user_id) DO NOTHING",
    [room.id, payload.sub],
  );
  return { room: { id: room.id, room_code: room.room_code, owner_id: room.owner_id, name: room.name, max_members: room.max_members } };
});

app.get("/rooms/:roomId/messages", async (request, reply) => {
  const payload = await authenticate(request, reply);
  if (!payload) return;
  const member = await pool.query(
    "SELECT 1 FROM room_members WHERE room_id = $1 AND user_id = $2",
    [request.params.roomId, payload.sub],
  );
  if (!member.rows[0]) return reply.code(403).send({ error: "You are not a member of this room." });
  const before = request.query.before ? new Date(request.query.before) : null;
  const result = before
    ? await pool.query(
      `SELECT m.id, m.room_id, m.sender_id, u.username AS sender_name, m.message_type, m.text, m.file_url, m.created_at
       FROM messages m JOIN users u ON u.id = m.sender_id
       WHERE m.room_id = $1 AND m.created_at < $2
       ORDER BY m.created_at DESC, m.id DESC LIMIT 50`,
      [request.params.roomId, before],
    )
    : await pool.query(
      `SELECT m.id, m.room_id, m.sender_id, u.username AS sender_name, m.message_type, m.text, m.file_url, m.created_at
       FROM messages m JOIN users u ON u.id = m.sender_id
       WHERE m.room_id = $1
       ORDER BY m.created_at DESC, m.id DESC LIMIT 50`,
      [request.params.roomId],
    );
  return { messages: result.rows.reverse() };
});

app.post("/rooms/:roomId/messages", async (request, reply) => {
  const payload = await authenticate(request, reply);
  if (!payload) return;
  const member = await pool.query(
    "SELECT 1 FROM room_members WHERE room_id = $1 AND user_id = $2",
    [request.params.roomId, payload.sub],
  );
  if (!member.rows[0]) return reply.code(403).send({ error: "You are not a member of this room." });
  const parsed = z.object({
    text: z.string().trim().min(1).max(4000),
  }).safeParse(request.body);
  if (!parsed.success) return reply.code(400).send({ error: "Message must contain 1 to 4000 characters." });
  const result = await pool.query(
    `INSERT INTO messages(room_id, sender_id, message_type, text)
     VALUES ($1, $2, 'text', $3)
     RETURNING id, room_id, sender_id, message_type, text, file_url, created_at`,
    [request.params.roomId, payload.sub, parsed.data.text],
  );
  const message = result.rows[0];
  broadcastToRoom(request.params.roomId, { type: "message", message });
  return reply.code(201).send({ message });
});

const roomSockets = new Map();

function broadcastToRoom(roomId, payload) {
  const sockets = roomSockets.get(String(roomId));
  if (!sockets) return;
  const encoded = JSON.stringify(payload);
  for (const socket of sockets) {
    if (socket.readyState === 1) socket.send(encoded);
  }
}

app.get("/ws/rooms/:roomId", { websocket: true }, async (socket, request) => {
  const token = request.query.token;
  let payload;
  try {
    payload = jwt.verify(token, jwtSecret);
  } catch {
    socket.close(4001, "Invalid token");
    return;
  }
  const member = await pool.query(
    "SELECT 1 FROM room_members WHERE room_id = $1 AND user_id = $2",
    [request.params.roomId, payload.sub],
  );
  if (!member.rows[0]) {
    socket.close(4003, "Not a room member");
    return;
  }
  const roomId = String(request.params.roomId);
  if (!roomSockets.has(roomId)) roomSockets.set(roomId, new Set());
  roomSockets.get(roomId).add(socket);
  socket.on("close", () => roomSockets.get(roomId)?.delete(socket));
});

await app.listen({ host: "0.0.0.0", port });

for (const signal of ["SIGINT", "SIGTERM"]) {
  process.once(signal, async () => {
    try {
      await app.close();
      await pool.end();
    } catch (error) {
      app.log.error({ err: error }, "Error while shutting down");
      process.exitCode = 1;
    }
  });
}
