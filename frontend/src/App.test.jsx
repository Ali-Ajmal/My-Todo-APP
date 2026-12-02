import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { cleanup, render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import App from './App.jsx';

// Minimal in-memory fake of the backend API
function mockApi(initial = []) {
  let todos = [...initial];
  let nextId = 1;
  const json = (status, body) =>
    Promise.resolve({ ok: status < 400, status, json: () => Promise.resolve(body) });

  return vi.fn((url, { method = 'GET', body } = {}) => {
    const id = url.split('/api/todos/')[1];
    if (method === 'GET') return json(200, todos);
    if (method === 'POST') {
      const todo = { id: String(nextId++), title: JSON.parse(body).title, completed: false };
      todos = [todo, ...todos];
      return json(201, todo);
    }
    if (method === 'PATCH') {
      todos = todos.map((t) => (t.id === id ? { ...t, ...JSON.parse(body) } : t));
      return json(200, todos.find((t) => t.id === id));
    }
    if (method === 'DELETE') {
      todos = todos.filter((t) => t.id !== id);
      return Promise.resolve({ ok: true, status: 204 });
    }
  });
}

beforeEach(() => {
  vi.stubGlobal('fetch', mockApi([{ id: 'a', title: 'Existing task', completed: false }]));
});

afterEach(() => {
  cleanup();
  vi.unstubAllGlobals();
});

describe('App', () => {
  it('loads and shows todos from the API', async () => {
    render(<App />);
    expect(await screen.findByText('Existing task')).toBeTruthy();
    expect(screen.getByText('1 item left')).toBeTruthy();
  });

  it('adds a todo', async () => {
    const user = userEvent.setup();
    render(<App />);
    await screen.findByText('Existing task');

    await user.type(screen.getByPlaceholderText('What needs to be done?'), 'Buy milk');
    await user.click(screen.getByRole('button', { name: 'Add' }));

    expect(await screen.findByText('Buy milk')).toBeTruthy();
    expect(screen.getByText('2 items left')).toBeTruthy();
  });

  it('completes and deletes a todo', async () => {
    const user = userEvent.setup();
    render(<App />);
    await screen.findByText('Existing task');

    await user.click(screen.getByRole('checkbox'));
    await waitFor(() => expect(screen.getByText('0 items left')).toBeTruthy());

    await user.click(screen.getByRole('button', { name: 'Delete' }));
    expect(await screen.findByText(/Nothing here yet/)).toBeTruthy();
  });

  it('shows an error banner when the API fails', async () => {
    vi.stubGlobal('fetch', vi.fn(() => Promise.reject(new Error('network down'))));
    render(<App />);
    expect(await screen.findByRole('alert')).toBeTruthy();
    expect(screen.getByRole('alert').textContent).toContain('network down');
  });
});
