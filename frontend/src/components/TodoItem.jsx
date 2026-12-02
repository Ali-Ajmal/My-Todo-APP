import { useState } from 'react';

export default function TodoItem({ todo, onToggle, onRename, onDelete }) {
  const [editing, setEditing] = useState(false);
  const [draft, setDraft] = useState(todo.title);

  function startEditing() {
    setDraft(todo.title);
    setEditing(true);
  }

  async function save() {
    const trimmed = draft.trim();
    setEditing(false);
    if (!trimmed || trimmed === todo.title) return;
    await onRename(todo.id, trimmed);
  }

  function handleKeyDown(e) {
    if (e.key === 'Enter') save();
    if (e.key === 'Escape') setEditing(false);
  }

  return (
    <li className={`todo-item ${todo.completed ? 'completed' : ''}`}>
      <input
        type="checkbox"
        checked={todo.completed}
        onChange={() => onToggle(todo.id, !todo.completed)}
        aria-label={`Mark "${todo.title}" as ${todo.completed ? 'not done' : 'done'}`}
      />

      {editing ? (
        <input
          className="edit-input"
          value={draft}
          maxLength={200}
          onChange={(e) => setDraft(e.target.value)}
          onBlur={save}
          onKeyDown={handleKeyDown}
          autoFocus
        />
      ) : (
        <span className="title" onDoubleClick={startEditing} title="Double-click to edit">
          {todo.title}
        </span>
      )}

      {!editing && (
        <div className="actions">
          <button className="icon" onClick={startEditing} aria-label="Edit">✎</button>
          <button className="icon danger" onClick={() => onDelete(todo.id)} aria-label="Delete">✕</button>
        </div>
      )}
    </li>
  );
}
