import { useEffect, useMemo, useState } from 'react';
import { todoApi } from './api.js';
import TodoForm from './components/TodoForm.jsx';
import TodoItem from './components/TodoItem.jsx';

const FILTERS = ['all', 'active', 'completed'];

export default function App() {
  const [todos, setTodos] = useState([]);
  const [filter, setFilter] = useState('all');
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');

  useEffect(() => {
    todoApi
      .list()
      .then(setTodos)
      .catch((err) => setError(`Could not load todos: ${err.message}`))
      .finally(() => setLoading(false));
  }, []);

  // Wraps an API call so errors show in the banner instead of crashing the UI
  async function run(action) {
    setError('');
    try {
      await action();
      return true;
    } catch (err) {
      setError(err.message);
      return false;
    }
  }

  const addTodo = (title) =>
    run(async () => {
      const created = await todoApi.create(title);
      setTodos((prev) => [created, ...prev]);
    });

  const toggleTodo = (id, completed) =>
    run(async () => {
      const updated = await todoApi.update(id, { completed });
      setTodos((prev) => prev.map((t) => (t.id === id ? updated : t)));
    });

  const renameTodo = (id, title) =>
    run(async () => {
      const updated = await todoApi.update(id, { title });
      setTodos((prev) => prev.map((t) => (t.id === id ? updated : t)));
    });

  const deleteTodo = (id) =>
    run(async () => {
      await todoApi.remove(id);
      setTodos((prev) => prev.filter((t) => t.id !== id));
    });

  const clearCompleted = () =>
    run(async () => {
      await todoApi.clearCompleted();
      setTodos((prev) => prev.filter((t) => !t.completed));
    });

  const visibleTodos = useMemo(() => {
    if (filter === 'active') return todos.filter((t) => !t.completed);
    if (filter === 'completed') return todos.filter((t) => t.completed);
    return todos;
  }, [todos, filter]);

  const activeCount = todos.filter((t) => !t.completed).length;
  const completedCount = todos.length - activeCount;

  return (
    <main className="app">
      <header>
        <h1>To-Do</h1>
        <p className="subtitle">React · Express · Amazon DocumentDB</p>
      </header>

      <section className="card">
        <TodoForm onAdd={addTodo} />

        {error && (
          <div className="error" role="alert">
            {error}
            <button className="icon" onClick={() => setError('')} aria-label="Dismiss">✕</button>
          </div>
        )}

        {loading ? (
          <p className="empty">Loading…</p>
        ) : visibleTodos.length === 0 ? (
          <p className="empty">
            {todos.length === 0 ? 'Nothing here yet. Add your first task above.' : `No ${filter} tasks.`}
          </p>
        ) : (
          <ul className="todo-list">
            {visibleTodos.map((todo) => (
              <TodoItem
                key={todo.id}
                todo={todo}
                onToggle={toggleTodo}
                onRename={renameTodo}
                onDelete={deleteTodo}
              />
            ))}
          </ul>
        )}

        {todos.length > 0 && (
          <footer className="toolbar">
            <span>
              {activeCount} {activeCount === 1 ? 'item' : 'items'} left
            </span>

            <div className="filters">
              {FILTERS.map((f) => (
                <button
                  key={f}
                  className={filter === f ? 'active' : ''}
                  onClick={() => setFilter(f)}
                >
                  {f[0].toUpperCase() + f.slice(1)}
                </button>
              ))}
            </div>

            <button className="link" onClick={clearCompleted} disabled={completedCount === 0}>
              Clear completed
            </button>
          </footer>
        )}
      </section>

      <p className="hint">Tip: double-click a task to edit it.</p>
    </main>
  );
}
