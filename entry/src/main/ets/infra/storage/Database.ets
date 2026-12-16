import { common } from '@kit.AbilityKit';
import { relationalStore } from '@kit.ArkData';

const DATABASE_NAME: string = 'proun.db';

/**
 * 应用本地关系型数据库，负责创建与持有 RdbStore。
 */
export class Database {
  private store: relationalStore.RdbStore;

  private constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  /**
   * 打开数据库并初始化表结构。
   * @param context 应用上下文。
   * @returns 数据库实例。
   */
  static async open(context: common.UIAbilityContext): Promise<Database> {
    const config: relationalStore.StoreConfig = {
      name: DATABASE_NAME,
      securityLevel: relationalStore.SecurityLevel.S1
    };
    const store = await relationalStore.getRdbStore(context, config);
    await store.executeSql(
      'CREATE TABLE IF NOT EXISTS sessions (' +
        'id TEXT PRIMARY KEY, ' +
        'title TEXT NOT NULL, ' +
        'created_at INTEGER NOT NULL, ' +
        'updated_at INTEGER NOT NULL)'
    );
    await store.executeSql(
      'CREATE TABLE IF NOT EXISTS messages (' +
        'id TEXT PRIMARY KEY, ' +
        'session_id TEXT NOT NULL, ' +
        'seq INTEGER NOT NULL, ' +
        'role TEXT NOT NULL, ' +
        'content TEXT NOT NULL, ' +
        'tool_calls_json TEXT NOT NULL, ' +
        'tool_call_id TEXT NOT NULL, ' +
        'tool_name TEXT NOT NULL, ' +
        'status TEXT NOT NULL, ' +
        'created_at INTEGER NOT NULL)'
    );
    await store.executeSql(
      'CREATE INDEX IF NOT EXISTS idx_messages_session_seq ON messages(session_id, seq)'
    );
    await store.executeSql(
      'CREATE TABLE IF NOT EXISTS model_configs (' +
        'id TEXT PRIMARY KEY, ' +
        'name TEXT NOT NULL, ' +
        'base_url TEXT NOT NULL, ' +
        'model TEXT NOT NULL, ' +
        'temperature REAL NOT NULL, ' +
        'max_tokens INTEGER NOT NULL, ' +
        'stream_enabled INTEGER NOT NULL, ' +
        'created_at INTEGER NOT NULL)'
    );
    return new Database(store);
  }

  /**
   * 获取底层 RdbStore 供仓储访问。
   * @returns RdbStore 实例。
   */
  getStore(): relationalStore.RdbStore {
    return this.store;
  }
}
