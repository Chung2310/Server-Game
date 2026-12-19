import { existsSync } from "node:fs";
import { fileURLToPath } from "node:url";

const path = fileURLToPath(new URL(".env", import.meta.url));
if (existsSync(path)) process.loadEnvFile(path);

export function readConfig(env = process.env) {
  const uri = env.MONGODB_URI?.trim() || "mongodb://127.0.0.1:27017";
  const username = env.MONGODB_USER || "";
  const password = env.MONGODB_PASSWORD || "";
  const authSource = env.MONGODB_AUTH_SOURCE?.trim() || "admin";
  // Leave the database name to the driver when the URI already contains it.
  const hasDatabase = /^mongodb(?:\+srv)?:\/\/[^/?]+\/[^/?]+/i.test(uri);
  const dbName = hasDatabase ? undefined : env.MONGODB_DB?.trim() || "spellbound_arena";
  return {
    admin: {
      name: env.ADMIN_USERNAME?.trim().toLowerCase() || "admin",
      password: env.ADMIN_PASSWORD || ""
    },
    mongodb: {
      uri,
      dbName,
      options: username ? {auth: {username, password}, authSource} : {}
    },
    cloudinary: {
      cloud_name: env.CLOUDINARY_CLOUD_NAME || "",
      api_key: env.CLOUDINARY_API_KEY || "",
      api_secret: env.CLOUDINARY_API_SECRET || ""
    }
  };
}

export const config = readConfig();
