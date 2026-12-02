const BASE_URL = `${(import.meta.env.VITE_API_URL || '').replace(/\/$/, '')}/api/todos`;

async function request(path = '', options = {}) {
  const res = await fetch(BASE_URL + path, {
    headers: { 'Content-Type': 'application/json' },
    ...options,
  });

  if (res.status === 204) return null;

  const data = await res.json().catch(() => ({}));
  if (!res.ok) {
    throw new Error(data.error || `Request failed (${res.status})`);
  }
  return data;
}

export const todoApi = {
  list: () => request(),
  create: (title) => request('', { method: 'POST', body: JSON.stringify({ title }) }),
  update: (id, changes) => request(`/${id}`, { method: 'PATCH', body: JSON.stringify(changes) }),
  remove: (id) => request(`/${id}`, { method: 'DELETE' }),
  clearCompleted: () => request('/completed', { method: 'DELETE' }),
};
