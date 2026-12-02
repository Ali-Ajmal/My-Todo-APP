import 'dotenv/config';
import { connectDb, closeDb } from './db.js';
import { createApp } from './app.js';

const PORT = Number(process.env.PORT || 5000);

async function start() {
  try {
    await connectDb();
    const app = createApp();
    const server = app.listen(PORT, () => console.log(`API listening on http://localhost:${PORT}`));

    const shutdown = async (signal) => {
      console.log(`${signal} received, shutting down...`);
      server.close(async () => {
        await closeDb();
        process.exit(0);
      });
    };
    process.on('SIGINT', () => shutdown('SIGINT'));
    process.on('SIGTERM', () => shutdown('SIGTERM'));
  } catch (err) {
    console.error('Failed to start server:', err.message);
    process.exit(1);
  }
}

start();
