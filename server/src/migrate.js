import dotenv from "dotenv";
import fs from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";
import mysql from "mysql2/promise";

const here = path.dirname(fileURLToPath(import.meta.url));
dotenv.config({ path: new URL("../../.env", import.meta.url) });
const sql = await fs.readFile(path.join(here, "schema.sql"), "utf8");
const connection = await mysql.createConnection({
  host: process.env.DB_HOST ?? "127.0.0.1",
  port: Number(process.env.DB_PORT ?? 3306),
  user: process.env.DB_USER ?? "huzeku",
  password: process.env.DB_PASSWORD ?? "",
  multipleStatements: true,
});
await connection.query(`CREATE DATABASE IF NOT EXISTS \`${process.env.DB_NAME ?? "huzeku"}\`
  CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci`);
await connection.changeUser({ database: process.env.DB_NAME ?? "huzeku" });
await connection.query(sql);
await connection.end();
console.log("Database schema is ready.");

