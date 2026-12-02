import 'dotenv/config';
import express from 'express';
import cors from 'cors';
import { connectDb, closeDb, pingDb } from './db.js';
import todosRouter from './routes/todos.js';

const app = express();
const PORT = Number(process.env.PORT || 5000);

// ----- Middleware -----
const origins = (process.env.CORS_ORIGIN || '*').split(',').map((o) => o.trim());
app.use(cors({ origin: origins.includes('*') ? '*' : origins }));
app.use(express.json({ limit: '10kb' }));

// Simple request logger
app.use((req, res, next) => {
  const start = Date.now();
  res.on('finish', () => {
    console.log(`${req.method} ${req.originalUrl} ${res.statusCode} ${Date.now() - start}ms`);
  });
  next();
});

// ----- Routes -----
// Health check (useful for ALB / ECS / Kubernetes probes)
app.get('/health', async (_req, res) => {
  try {
    await pingDb();
    res.json({ status: 'ok', db: 'up' });
  } catch (err) {
    res.status(503).json({ status: 'error', db: 'down', message: err.message });
  }
});

app.use('/api/todos', todosRouter);

// 404 for unknown routes
app.use((_req, res) => res.status(404).json({ error: 'Not found' }));

// Central error handler (Express 5 forwards async errors here automatically)
app.use((err, _req, res, _next) => {
  console.error(err);
  if (err.type === 'entity.parse.failed') {
    return res.status(400).json({ error: 'Invalid JSON body' });
  }
  res.status(500).json({ error: 'Internal server error' });
});

// ----- Startup -----
async function start() {
  try {
    await connectDb();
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
