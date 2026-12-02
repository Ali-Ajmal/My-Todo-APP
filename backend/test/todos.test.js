import { describe, it, before, after, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import request from 'supertest';
import { MongoMemoryServer } from 'mongodb-memory-server';
import { connectDb, closeDb, getDb } from '../src/db.js';
import { createApp } from '../src/app.js';

let mongo;
let app;

before(async () => {
  // Uses an in-memory MongoDB so tests need no external database
  mongo = await MongoMemoryServer.create();
  process.env.MONGODB_URI = mongo.getUri();
  process.env.DB_NAME = 'todoapp_test';
  process.env.DB_TLS = 'false';
  await connectDb();
  app = createApp();
});

after(async () => {
  await closeDb();
  await mongo?.stop();
});

beforeEach(async () => {
  await getDb().collection('todos').deleteMany({});
});

describe('GET /health', () => {
  it('reports ok when the database is up', async () => {
    const res = await request(app).get('/health');
    assert.equal(res.status, 200);
    assert.equal(res.body.status, 'ok');
  });
});

describe('/api/todos', () => {
  it('creates and lists todos (newest first)', async () => {
    await request(app).post('/api/todos').send({ title: 'first' }).expect(201);
    const created = await request(app).post('/api/todos').send({ title: '  second  ' }).expect(201);

    assert.equal(created.body.title, 'second');
    assert.equal(created.body.completed, false);
    assert.match(created.body.id, /^[a-f\d]{24}$/);

    const list = await request(app).get('/api/todos').expect(200);
    assert.deepEqual(list.body.map((t) => t.title), ['second', 'first']);
  });

  it('rejects a missing or too-long title', async () => {
    await request(app).post('/api/todos').send({}).expect(400);
    await request(app).post('/api/todos').send({ title: '   ' }).expect(400);
    await request(app).post('/api/todos').send({ title: 'x'.repeat(201) }).expect(400);
  });

  it('updates title and completed', async () => {
    const { body: todo } = await request(app).post('/api/todos').send({ title: 'old' });

    const res = await request(app)
      .patch(`/api/todos/${todo.id}`)
      .send({ title: 'new', completed: true })
      .expect(200);
    assert.equal(res.body.title, 'new');
    assert.equal(res.body.completed, true);

    await request(app).patch(`/api/todos/${todo.id}`).send({ completed: 'yes' }).expect(400);
    await request(app).patch(`/api/todos/${todo.id}`).send({}).expect(400);
  });

  it('filters by status', async () => {
    const { body: a } = await request(app).post('/api/todos').send({ title: 'a' });
    await request(app).post('/api/todos').send({ title: 'b' });
    await request(app).patch(`/api/todos/${a.id}`).send({ completed: true });

    const active = await request(app).get('/api/todos?status=active').expect(200);
    const completed = await request(app).get('/api/todos?status=completed').expect(200);
    assert.deepEqual(active.body.map((t) => t.title), ['b']);
    assert.deepEqual(completed.body.map((t) => t.title), ['a']);

    await request(app).get('/api/todos?status=bogus').expect(400);
  });

  it('deletes one todo and clears completed', async () => {
    const { body: a } = await request(app).post('/api/todos').send({ title: 'a' });
    const { body: b } = await request(app).post('/api/todos').send({ title: 'b' });
    await request(app).post('/api/todos').send({ title: 'c' });

    await request(app).delete(`/api/todos/${a.id}`).expect(204);
    await request(app).delete(`/api/todos/${a.id}`).expect(404);

    await request(app).patch(`/api/todos/${b.id}`).send({ completed: true });
    const cleared = await request(app).delete('/api/todos/completed').expect(200);
    assert.equal(cleared.body.deleted, 1);

    const list = await request(app).get('/api/todos');
    assert.deepEqual(list.body.map((t) => t.title), ['c']);
  });

  it('returns 400 for invalid ids and 404 for unknown ones', async () => {
    await request(app).get('/api/todos/not-an-id').expect(400);
    await request(app).get('/api/todos/000000000000000000000000').expect(404);
  });

  it('returns 400 for malformed JSON', async () => {
    await request(app)
      .post('/api/todos')
      .set('Content-Type', 'application/json')
      .send('{bad json')
      .expect(400);
  });
});
