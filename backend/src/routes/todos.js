import { Router } from 'express';
import { ObjectId } from 'mongodb';
import { getDb } from '../db.js';

const router = Router();
const todos = () => getDb().collection('todos');

const MAX_TITLE_LENGTH = 200;

// Shape sent to the frontend (hide Mongo's _id format)
const toApi = (doc) => ({
  id: doc._id.toString(),
  title: doc.title,
  completed: doc.completed,
  createdAt: doc.createdAt,
  updatedAt: doc.updatedAt,
});

function parseId(id) {
  return /^[a-f\d]{24}$/i.test(id) ? new ObjectId(id) : null;
}

function validateTitle(title) {
  if (typeof title !== 'string') return 'Title must be a string';
  const trimmed = title.trim();
  if (!trimmed) return 'Title is required';
  if (trimmed.length > MAX_TITLE_LENGTH) return `Title must be at most ${MAX_TITLE_LENGTH} characters`;
  return null;
}

// GET /api/todos?status=all|active|completed
router.get('/', async (req, res) => {
  const { status = 'all' } = req.query;
  const filter = {};
  if (status === 'active') filter.completed = false;
  else if (status === 'completed') filter.completed = true;
  else if (status !== 'all') return res.status(400).json({ error: 'status must be all, active or completed' });

  const docs = await todos().find(filter).sort({ createdAt: -1, _id: -1 }).toArray();
  res.json(docs.map(toApi));
});

// GET /api/todos/:id
router.get('/:id', async (req, res) => {
  const _id = parseId(req.params.id);
  if (!_id) return res.status(400).json({ error: 'Invalid todo id' });

  const doc = await todos().findOne({ _id });
  if (!doc) return res.status(404).json({ error: 'Todo not found' });
  res.json(toApi(doc));
});

// POST /api/todos  { title }
router.post('/', async (req, res) => {
  const error = validateTitle(req.body?.title);
  if (error) return res.status(400).json({ error });

  const now = new Date();
  const doc = { title: req.body.title.trim(), completed: false, createdAt: now, updatedAt: now };
  const result = await todos().insertOne(doc);
  res.status(201).json(toApi({ ...doc, _id: result.insertedId }));
});

// DELETE /api/todos/completed  -> clears all completed todos
// (declared before /:id so "completed" isn't treated as an id)
router.delete('/completed', async (_req, res) => {
  const result = await todos().deleteMany({ completed: true });
  res.json({ deleted: result.deletedCount });
});

// PATCH /api/todos/:id  { title?, completed? }
router.patch('/:id', async (req, res) => {
  const _id = parseId(req.params.id);
  if (!_id) return res.status(400).json({ error: 'Invalid todo id' });

  const { title, completed } = req.body ?? {};
  const changes = {};

  if (title !== undefined) {
    const error = validateTitle(title);
    if (error) return res.status(400).json({ error });
    changes.title = title.trim();
  }
  if (completed !== undefined) {
    if (typeof completed !== 'boolean') return res.status(400).json({ error: 'completed must be a boolean' });
    changes.completed = completed;
  }
  if (Object.keys(changes).length === 0) {
    return res.status(400).json({ error: 'Nothing to update. Send title and/or completed.' });
  }

  changes.updatedAt = new Date();
  const doc = await todos().findOneAndUpdate({ _id }, { $set: changes }, { returnDocument: 'after' });
  if (!doc) return res.status(404).json({ error: 'Todo not found' });
  res.json(toApi(doc));
});

// DELETE /api/todos/:id
router.delete('/:id', async (req, res) => {
  const _id = parseId(req.params.id);
  if (!_id) return res.status(400).json({ error: 'Invalid todo id' });

  const result = await todos().deleteOne({ _id });
  if (result.deletedCount === 0) return res.status(404).json({ error: 'Todo not found' });
  res.status(204).end();
});

export default router;
