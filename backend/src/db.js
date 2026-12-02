import { MongoClient } from 'mongodb';

let client;
let db;

/**
 * Connects to Amazon DocumentDB (or any MongoDB-compatible server).
 *
 * DocumentDB specifics handled here:
 *  - TLS is on by default for DocumentDB clusters, so we pass the Amazon CA bundle.
 *  - DocumentDB does not support retryable writes -> retryWrites: false.
 *  - When tunnelling through a bastion (localhost:27017), the cert hostname won't
 *    match, so tlsAllowInvalidHostnames can be switched on via env.
 */
export async function connectDb() {
  const uri = process.env.MONGODB_URI;
  if (!uri) {
    throw new Error('MONGODB_URI is not set. Copy .env.example to .env and fill it in.');
  }

  const options = {
    retryWrites: false,
    serverSelectionTimeoutMS: 10_000,
    maxPoolSize: Number(process.env.DB_MAX_POOL_SIZE || 10),
  };

  if (process.env.DB_TLS === 'true') {
    options.tls = true;
    if (process.env.DB_TLS_CA_FILE) {
      options.tlsCAFile = process.env.DB_TLS_CA_FILE;
    }
    if (process.env.DB_TLS_ALLOW_INVALID_HOSTNAMES === 'true') {
      options.tlsAllowInvalidHostnames = true;
    }
  }

  client = new MongoClient(uri, options);
  await client.connect();

  db = client.db(process.env.DB_NAME || 'todoapp');

  // Index used by the default "newest first" listing
  await db.collection('todos').createIndex({ createdAt: -1 });

  console.log(`Connected to database "${db.databaseName}"`);
  return db;
}

export function getDb() {
  if (!db) throw new Error('Database not connected yet. Call connectDb() first.');
  return db;
}

export async function pingDb() {
  await getDb().command({ ping: 1 });
}

export async function closeDb() {
  if (client) await client.close();
}
