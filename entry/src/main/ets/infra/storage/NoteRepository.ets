import { relationalStore } from '@kit.ArkData';
import { newId } from '../../common/Ids';
import { Note, NoteGateway } from '../../domain/tools/NoteGateway';
import { Database } from './Database';

/**
 * 本地笔记仓储。
 */
export class NoteRepository implements NoteGateway {
  private db: Database;

  constructor(db: Database) {
    this.db = db;
  }

  private readNote(resultSet: relationalStore.ResultSet): Note {
    return new Note(
      resultSet.getString(resultSet.getColumnIndex('id')),
      resultSet.getString(resultSet.getColumnIndex('title')),
      resultSet.getString(resultSet.getColumnIndex('content')),
      resultSet.getLong(resultSet.getColumnIndex('created_at')),
      resultSet.getLong(resultSet.getColumnIndex('updated_at'))
    );
  }

  async create(title: string, content: string): Promise<Note> {
    const id = newId('note');
    const now = Date.now();
    const args: relationalStore.ValueType[] = [id, title, content, now, now];
    await this.db.getStore().executeSql(
      'INSERT INTO notes(id, title, content, created_at, updated_at) VALUES (?, ?, ?, ?, ?)', args
    );
    return new Note(id, title, content, now, now);
  }

  async list(limit: number): Promise<Note[]> {
    const args: relationalStore.ValueType[] = [limit];
    const resultSet = await this.db.getStore().querySql(
      'SELECT id, title, content, created_at, updated_at FROM notes ORDER BY updated_at DESC LIMIT ?', args
    );
    const notes: Note[] = [];
    try {
      while (resultSet.goToNextRow()) {
        notes.push(this.readNote(resultSet));
      }
    } finally {
      resultSet.close();
    }
    return notes;
  }

  async search(query: string, limit: number): Promise<Note[]> {
    const escaped = query.replace(/\\/g, '\\\\').replace(/%/g, '\\%').replace(/_/g, '\\_');
    const like = `%${escaped}%`;
    const args: relationalStore.ValueType[] = [like, like, limit];
    const resultSet = await this.db.getStore().querySql(
      "SELECT id, title, content, created_at, updated_at FROM notes " +
        "WHERE title LIKE ? ESCAPE '\\' OR content LIKE ? ESCAPE '\\' ORDER BY updated_at DESC LIMIT ?",
      args
    );
    const notes: Note[] = [];
    try {
      while (resultSet.goToNextRow()) {
        notes.push(this.readNote(resultSet));
      }
    } finally {
      resultSet.close();
    }
    return notes;
  }

  async get(noteId: string): Promise<Note | null> {
    const args: relationalStore.ValueType[] = [noteId];
    const resultSet = await this.db.getStore().querySql(
      'SELECT id, title, content, created_at, updated_at FROM notes WHERE id = ?', args
    );
    try {
      if (resultSet.goToNextRow()) {
        return this.readNote(resultSet);
      }
      return null;
    } finally {
      resultSet.close();
    }
  }

  async update(noteId: string, title: string, content: string): Promise<Note | null> {
    const existing = await this.get(noteId);
    if (existing === null) {
      return null;
    }
    const now = Date.now();
    const args: relationalStore.ValueType[] = [title, content, now, noteId];
    await this.db.getStore().executeSql(
      'UPDATE notes SET title = ?, content = ?, updated_at = ? WHERE id = ?', args
    );
    return new Note(noteId, title, content, existing.createdAt, now);
  }

  async remove(noteId: string): Promise<boolean> {
    const existing = await this.get(noteId);
    if (existing === null) {
      return false;
    }
    const args: relationalStore.ValueType[] = [noteId];
    await this.db.getStore().executeSql('DELETE FROM notes WHERE id = ?', args);
    return true;
  }
}
