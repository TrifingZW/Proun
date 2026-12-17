import { relationalStore } from '@kit.ArkData';
import { ChatMessage, parseToolCalls, serializeToolCalls } from '../../domain/models/ChatMessage';
import { Session, SessionKind } from '../../domain/models/Session';
import { Database } from './Database';

/**
 * 会话与消息持久化仓储。
 */
export class SessionRepository {
  private db: Database;

  constructor(db: Database) {
    this.db = db;
  }

  /**
   * 查询全部会话，按最近更新时间倒序。
   * @returns 会话列表。
   */
  async listSessions(): Promise<Session[]> {
    const resultSet = await this.db.getStore().querySql(
      'SELECT id, title, kind, created_at, updated_at FROM sessions WHERE kind = ? ORDER BY updated_at DESC',
      [SessionKind.CHAT]
    );
    const sessions: Session[] = [];
    try {
      while (resultSet.goToNextRow()) {
        const id = resultSet.getString(resultSet.getColumnIndex('id'));
        const title = resultSet.getString(resultSet.getColumnIndex('title'));
        const kind = resultSet.getString(resultSet.getColumnIndex('kind'));
        const createdAt = resultSet.getLong(resultSet.getColumnIndex('created_at'));
        const updatedAt = resultSet.getLong(resultSet.getColumnIndex('updated_at'));
        const session = new Session(title, kind);
        session.id = id;
        session.createdAt = createdAt;
        session.updatedAt = updatedAt;
        sessions.push(session);
      }
    } finally {
      resultSet.close();
    }
    return sessions;
  }

  /**
   * 插入新会话。
   * @param session 会话对象。
   */
  async insertSession(session: Session): Promise<void> {
    const args: relationalStore.ValueType[] = [session.id, session.title, session.kind, session.createdAt,
      session.updatedAt];
    await this.db.getStore().executeSql(
      'INSERT INTO sessions(id, title, kind, created_at, updated_at) VALUES (?, ?, ?, ?, ?)', args
    );
  }

  /**
   * 更新会话标题。
   * @param sessionId 会话 ID。
   * @param title 新标题。
   */
  async updateSessionTitle(sessionId: string, title: string): Promise<void> {
    const args: relationalStore.ValueType[] = [title, sessionId];
    await this.db.getStore().executeSql('UPDATE sessions SET title = ? WHERE id = ?', args);
  }

  /**
   * 删除会话及其全部消息。
   * @param sessionId 会话 ID。
   */
  async deleteSession(sessionId: string): Promise<void> {
    const args: relationalStore.ValueType[] = [sessionId];
    await this.db.getStore().executeSql('DELETE FROM messages WHERE session_id = ?', args);
    await this.db.getStore().executeSql('DELETE FROM sessions WHERE id = ?', args);
  }

  /**
   * 查询会话消息，按序号升序。
   * @param sessionId 会话 ID。
   * @returns 消息列表。
   */
  async listMessages(sessionId: string): Promise<ChatMessage[]> {
    const args: relationalStore.ValueType[] = [sessionId];
    const resultSet = await this.db.getStore().querySql(
      'SELECT id, session_id, seq, role, content, tool_calls_json, tool_call_id, tool_name, status, created_at ' +
        'FROM messages WHERE session_id = ? ORDER BY seq ASC',
      args
    );
    const messages: ChatMessage[] = [];
    try {
      while (resultSet.goToNextRow()) {
        const role = resultSet.getString(resultSet.getColumnIndex('role'));
        const content = resultSet.getString(resultSet.getColumnIndex('content'));
        const message = new ChatMessage(role, content);
        message.id = resultSet.getString(resultSet.getColumnIndex('id'));
        message.sessionId = resultSet.getString(resultSet.getColumnIndex('session_id'));
        message.seq = resultSet.getLong(resultSet.getColumnIndex('seq'));
        message.toolCalls = parseToolCalls(resultSet.getString(resultSet.getColumnIndex('tool_calls_json')));
        message.toolCallId = resultSet.getString(resultSet.getColumnIndex('tool_call_id'));
        message.toolName = resultSet.getString(resultSet.getColumnIndex('tool_name'));
        message.status = resultSet.getString(resultSet.getColumnIndex('status'));
        message.createdAt = resultSet.getLong(resultSet.getColumnIndex('created_at'));
        messages.push(message);
      }
    } finally {
      resultSet.close();
    }
    return messages;
  }

  /**
   * 追加一条消息并分配递增序号，同时更新会话最近活跃时间。
   * @param message 消息对象。
   */
  async appendMessage(message: ChatMessage): Promise<void> {
    const store = this.db.getStore();
    const args: relationalStore.ValueType[] = [
      message.id,
      message.sessionId,
      message.sessionId,
      message.role,
      message.content,
      serializeToolCalls(message.toolCalls),
      message.toolCallId,
      message.toolName,
      message.status,
      message.createdAt
    ];
    await store.executeSql(
      'INSERT INTO messages(id, session_id, seq, role, content, tool_calls_json, tool_call_id, tool_name, status, ' +
        'created_at) VALUES (?, ?, (SELECT COALESCE(MAX(seq), 0) + 1 FROM messages WHERE session_id = ?), ' +
        '?, ?, ?, ?, ?, ?, ?)',
      args
    );
    const touchArgs: relationalStore.ValueType[] = [message.createdAt, message.sessionId];
    await store.executeSql('UPDATE sessions SET updated_at = ? WHERE id = ?', touchArgs);
  }

  /**
   * 计算会话的下一条消息序号。
   * @param sessionId 会话 ID。
   * @returns 下一条序号。
   */
}
