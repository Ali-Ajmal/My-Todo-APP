import express from 'express';
import cors from 'cors';
import { pingDb } from './db.js';
import todosRouter from './routes/todos.js';

// Builds the Express app without starting it, so tests can import it directly.
export function createApp() {
  const app = express();

  // ----- Middleware -----
  const origins = (process.env.CORS_ORIGIN || '*').split(',').map((o) => o.trim());
  app.use(cors({ origin: origins.includes('*') ? '*' : origins }));
  app.use(express.json({ limit: '10kb' }));

  // Simple request logger (silenced during tests)
  if (process.env.NODE_ENV !== 'test') {
    app.use((req, res, next) => {
      const start = Date.now();
      res.on('finish', () => {
        console.log(`${req.method} ${req.originalUrl} ${res.statusCode} ${Date.now() - start}ms`);
      });
      next();
    });
  }

  // ----- Routes -----
  // Health check: used by the deploy script and load balancers
  app.get('/health', async (_req, res) => {
    try {
      await pingDb();
      res.json({ status: 'ok', db: 'up', version: process.env.APP_VERSION || 'dev' });
    } catch (err) {
      console.error('Health check failed:', err.message);
      res.status(503).json({ status: 'error', db: 'down' });
    }
  });

  app.use('/api/todos', todosRouter);

  // 404 for unknown routes
  app.use((_req, res) => res.status(404).json({ error: 'Not found' }));

  // Central error handler (Express 5 forwards async errors here automatically)
  app.use((err, _req, res, _next) => {
    if (err.type === 'entity.parse.failed') {
      return res.status(400).json({ error: 'Invalid JSON body' });
    }
    console.error(err);
    res.status(500).json({ error: 'Internal server error' });
  });

  return app;
}
