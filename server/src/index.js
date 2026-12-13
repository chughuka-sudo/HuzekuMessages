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
    await pool.execute("SELECT 1");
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
    const [insertResult] = await pool.execute(
      "INSERT INTO users(username, password_hash) VALUES (?, ?)",
      [username, passwordHash],
    );
    const [rows] = await pool.execute(
      "SELECT id, username, avatar_url, created_at FROM users WHERE id = ?",
      [insertResult.insertId],
    );
    const user = rows[0];
    const token = jwt.sign({ sub: String(user.id), username: user.username }, jwtSecret, { expiresIn: "30d" });
    return reply.code(201).send({ token, user });
  } catch (error) {
    if (error.code === "ER_DUP_ENTRY") {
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
  const [rows] = await pool.execute(
    "SELECT id, username, password_hash, avatar_url, created_at FROM users WHERE username = ?",
    [username],
  );
  const user = rows[0];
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
  const [rows] = await pool.execute(
    "SELECT id, username, avatar_url, created_at FROM users WHERE id = ?",
    [payload.sub],
  );
  if (!rows[0]) return reply.code(404).send({ error: "User not found." });
  return { user: rows[0] };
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
    await pool.execute(
      "UPDATE users SET username = COALESCE(?, username) WHERE id = ?",
      [parsed.data.username ?? null, payload.sub],
    );
    const [rows] = await pool.execute(
      "SELECT id, username, avatar_url, created_at FROM users WHERE id = ?",
      [payload.sub],
    );
    return { user: rows[0] };
  } catch (error) {
    if (error.code === "ER_DUP_ENTRY") return reply.code(409).send({ error: "Username is already taken." });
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

  const client = await pool.getConnection();
  try {
    await client.beginTransaction();
    const [numberRows] = await client.execute(
      "SELECT COALESCE(MAX(creation_number), 0) + 1 AS next_number FROM rooms WHERE owner_id = ?",
      [payload.sub],
    );
    const creationNumber = numberRows[0].next_number;
    const roomCode = `${payload.sub}#${creationNumber}`;
    const passwordHash = parsed.data.password ? await argon2.hash(parsed.data.password) : null;
    const [roomInsert] = await client.execute(
      `INSERT INTO rooms(room_code, owner_id, name, password_hash, max_members, creation_number)
       VALUES (?, ?, ?, ?, ?, ?)`,
      [roomCode, payload.sub, parsed.data.name, passwordHash, parsed.data.max_members, creationNumber],
    );
    await client.execute(
      "INSERT INTO room_members(room_id, user_id, role) VALUES (?, ?, 'owner')",
      [roomInsert.insertId, payload.sub],
    );
    await client.commit();
    const [roomRows] = await pool.execute(
      "SELECT id, room_code, owner_id, name, max_members, created_at FROM rooms WHERE id = ?",
      [roomInsert.insertId],
    );
    return reply.code(201).send({ room: roomRows[0] });
  } catch (error) {
    await client.rollback();
    throw error;
  } finally {
    client.release();
  }
});

app.get("/rooms", async (request, reply) => {
  const payload = await authenticate(request, reply);
  if (!payload) return;
  const [rows] = await pool.execute(
    `SELECT r.id, r.room_code, r.owner_id, r.name, r.max_members, r.created_at
     FROM rooms r
     JOIN room_members m ON m.room_id = r.id
     WHERE m.user_id = ?
     ORDER BY r.created_at DESC`,
    [payload.sub],
  );
  return { rooms: rows };
});

app.get("/rooms/:roomId/members", async (request, reply) => {
  const payload = await authenticate(request, reply);
  if (!payload) return;
  const [memberRows] = await pool.execute(
    "SELECT 1 FROM room_members WHERE room_id = ? AND user_id = ?",
    [request.params.roomId, payload.sub],
  );
  if (!memberRows[0]) return reply.code(403).send({ error: "You are not a member of this room." });
  const [rows] = await pool.execute(
    `SELECT u.id, u.username, u.avatar_url, u.created_at, rm.role, rm.joined_at
     FROM room_members rm
     JOIN users u ON u.id = rm.user_id
     WHERE rm.room_id = ?
     ORDER BY rm.joined_at ASC`,
    [request.params.roomId],
  );
  return { members: rows };
});

app.delete("/rooms/:roomId/membership", async (request, reply) => {
  const payload = await authenticate(request, reply);
  if (!payload) return;
  const [roomRows] = await pool.execute(
    "SELECT owner_id FROM rooms WHERE id = ?",
    [request.params.roomId],
  );
  if (!roomRows[0]) return reply.code(404).send({ error: "Room not found." });
  if (String(roomRows[0].owner_id) === String(payload.sub)) {
    return reply.code(409).send({ error: "Owner must delete the room instead of leaving it." });
  }
  await pool.execute(
    "DELETE FROM room_members WHERE room_id = ? AND user_id = ?",
    [request.params.roomId, payload.sub],
  );
  return reply.code(204).send();
});

app.post("/rooms/:code/join", async (request, reply) => {
  const payload = await authenticate(request, reply);
  if (!payload) return;
  const parsed = z.object({ password: z.string().optional() }).safeParse(request.body ?? {});
  if (!parsed.success) return reply.code(400).send({ error: "Invalid password." });

  const [roomRows] = await pool.execute(
    "SELECT id, room_code, owner_id, name, password_hash, max_members FROM rooms WHERE room_code = ?",
    [request.params.code],
  );
  const room = roomRows[0];
  if (!room) return reply.code(404).send({ error: "Room not found." });
  if (room.password_hash) {
    if (!parsed.data.password || !(await argon2.verify(room.password_hash, parsed.data.password))) {
      return reply.code(403).send({ error: "Incorrect room password." });
    }
  }

  const [countRows] = await pool.execute(
    "SELECT COUNT(*) AS count FROM room_members WHERE room_id = ?",
    [room.id],
  );
  const memberCount = Number(countRows[0].count);
  const [existingRows] = await pool.execute(
    "SELECT 1 FROM room_members WHERE room_id = ? AND user_id = ?",
    [room.id, payload.sub],
  );
  if (!existingRows[0] && memberCount >= room.max_members) {
    return reply.code(409).send({ error: "Room is full." });
  }
  await pool.execute(
    "INSERT IGNORE INTO room_members(room_id, user_id, role) VALUES (?, ?, 'member')",
    [room.id, payload.sub],
  );
  return { room: { id: room.id, room_code: room.room_code, owner_id: room.owner_id, name: room.name, max_members: room.max_members } };
});

app.get("/rooms/:roomId/messages", async (request, reply) => {
  const payload = await authenticate(request, reply);
  if (!payload) return;
  const [memberRows] = await pool.execute(
    "SELECT 1 FROM room_members WHERE room_id = ? AND user_id = ?",
    [request.params.roomId, payload.sub],
  );
  if (!memberRows[0]) return reply.code(403).send({ error: "You are not a member of this room." });
  const before = request.query.before ? new Date(request.query.before) : null;
  const [rows] = before
    ? await pool.execute(
      `SELECT m.id, m.room_id, m.sender_id, u.username AS sender_name, m.message_type, m.text, m.file_url, m.created_at
       FROM messages m JOIN users u ON u.id = m.sender_id
       WHERE m.room_id = ? AND m.created_at < ?
       ORDER BY m.created_at DESC, m.id DESC LIMIT 50`,
      [request.params.roomId, before],
    )
    : await pool.execute(
      `SELECT m.id, m.room_id, m.sender_id, u.username AS sender_name, m.message_type, m.text, m.file_url, m.created_at
       FROM messages m JOIN users u ON u.id = m.sender_id
       WHERE m.room_id = ?
       ORDER BY m.created_at DESC, m.id DESC LIMIT 50`,
      [request.params.roomId],
    );
  return { messages: rows.reverse() };
});

app.post("/rooms/:roomId/messages", async (request, reply) => {
  const payload = await authenticate(request, reply);
  if (!payload) return;
  const [memberRows] = await pool.execute(
    "SELECT 1 FROM room_members WHERE room_id = ? AND user_id = ?",
    [request.params.roomId, payload.sub],
  );
  if (!memberRows[0]) return reply.code(403).send({ error: "You are not a member of this room." });
  const parsed = z.object({
    text: z.string().trim().min(1).max(4000),
  }).safeParse(request.body);
  if (!parsed.success) return reply.code(400).send({ error: "Message must contain 1 to 4000 characters." });
  const [insertResult] = await pool.execute(
    `INSERT INTO messages(room_id, sender_id, message_type, text)
     VALUES (?, ?, 'text', ?)`,
    [request.params.roomId, payload.sub, parsed.data.text],
  );
  const [messageRows] = await pool.execute(
    `SELECT m.id, m.room_id, m.sender_id, u.username AS sender_name, m.message_type, m.text, m.file_url, m.created_at
     FROM messages m JOIN users u ON u.id = m.sender_id WHERE m.id = ?`,
    [insertResult.insertId],
  );
  const message = messageRows[0];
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
  const [memberRows] = await pool.execute(
    "SELECT 1 FROM room_members WHERE room_id = ? AND user_id = ?",
    [request.params.roomId, payload.sub],
  );
  if (!memberRows[0]) {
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
