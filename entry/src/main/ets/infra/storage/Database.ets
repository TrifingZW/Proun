import { common } from '@kit.AbilityKit';
import { relationalStore } from '@kit.ArkData';

const DATABASE_NAME: string = 'proun.db';

/**
 * 应用本地关系型数据库，负责创建、迁移与持有 RdbStore。
 */
export class Database {
  private store: relationalStore.RdbStore;

  private constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  /**
   * 打开数据库并初始化/迁移表结构。
   * @param context 应用上下文。
   * @returns 数据库实例。
   */
  static async open(context: common.Context): Promise<Database> {
    const config: relationalStore.StoreConfig = {
      name: DATABASE_NAME,
      securityLevel: relationalStore.SecurityLevel.S1
    };
    const store = await relationalStore.getRdbStore(context, config);
    await store.executeSql(
      'CREATE TABLE IF NOT EXISTS sessions (' +
        'id TEXT PRIMARY KEY, ' +
        'title TEXT NOT NULL, ' +
        'kind TEXT NOT NULL DEFAULT \'chat\', ' +
        'created_at INTEGER NOT NULL, ' +
        'updated_at INTEGER NOT NULL)'
    );
    await Database.ensureColumn(store, 'sessions', 'kind', 'TEXT NOT NULL DEFAULT \'chat\'');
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
    await store.executeSql(
      'CREATE TABLE IF NOT EXISTS tasks (' +
        'id TEXT PRIMARY KEY, ' +
        'goal TEXT NOT NULL, ' +
        'kind TEXT NOT NULL DEFAULT \'delegate\', ' +
        'watch_spec_json TEXT NOT NULL DEFAULT \'\', ' +
        'failure_count INTEGER NOT NULL DEFAULT 0, ' +
        'repeat_type TEXT NOT NULL, ' +
        'hour INTEGER NOT NULL, ' +
        'minute INTEGER NOT NULL, ' +
        'day_offset INTEGER NOT NULL, ' +
        'weekday INTEGER NOT NULL, ' +
        'due_at INTEGER NOT NULL, ' +
        'status TEXT NOT NULL, ' +
        'session_id TEXT NOT NULL, ' +
        'reminder_id INTEGER NOT NULL, ' +
        'claim_token TEXT NOT NULL, ' +
        'last_result TEXT NOT NULL, ' +
        'last_error TEXT NOT NULL, ' +
        'created_at INTEGER NOT NULL, ' +
        'updated_at INTEGER NOT NULL, ' +
        'last_run_at INTEGER NOT NULL, ' +
        'run_count INTEGER NOT NULL)'
    );
    await Database.ensureColumn(store, 'tasks', 'kind', 'TEXT NOT NULL DEFAULT \'delegate\'');
    await Database.ensureColumn(store, 'tasks', 'watch_spec_json', 'TEXT NOT NULL DEFAULT \'\'');
    await Database.ensureColumn(store, 'tasks', 'failure_count', 'INTEGER NOT NULL DEFAULT 0');
    await store.executeSql(
      'CREATE INDEX IF NOT EXISTS idx_tasks_status_due ON tasks(status, due_at)'
    );
    await store.executeSql(
      'CREATE TABLE IF NOT EXISTS task_watch_state (' +
        'task_id TEXT PRIMARY KEY, ' +
        'cursor_at INTEGER NOT NULL, ' +
        'updated_at INTEGER NOT NULL)'
    );
    await store.executeSql(
      'CREATE TABLE IF NOT EXISTS task_seen_items (' +
        'task_id TEXT NOT NULL, ' +
        'item_key TEXT NOT NULL, ' +
        'title TEXT NOT NULL, ' +
        'url TEXT NOT NULL, ' +
        'published_at INTEGER NOT NULL, ' +
        'seen_at INTEGER NOT NULL, ' +
        'PRIMARY KEY(task_id, item_key))'
    );
    await store.executeSql(
      'CREATE TABLE IF NOT EXISTS task_runs (' +
        'id TEXT PRIMARY KEY, ' +
        'task_id TEXT NOT NULL, ' +
        'started_at INTEGER NOT NULL, ' +
        'finished_at INTEGER NOT NULL, ' +
        'status TEXT NOT NULL, ' +
        'new_count INTEGER NOT NULL, ' +
        'summary TEXT NOT NULL, ' +
        'sources_json TEXT NOT NULL, ' +
        'error TEXT NOT NULL)'
    );
    await store.executeSql(
      'CREATE INDEX IF NOT EXISTS idx_task_runs_task_time ON task_runs(task_id, started_at)'
    );
    await store.executeSql(
      'CREATE TABLE IF NOT EXISTS notes (' +
        'id TEXT PRIMARY KEY, ' +
        'title TEXT NOT NULL, ' +
        'content TEXT NOT NULL, ' +
        'created_at INTEGER NOT NULL, ' +
        'updated_at INTEGER NOT NULL)'
    );
    return new Database(store);
  }

  /**
   * 检查并补充缺失列，兼容既有数据库。
   * @param store 数据库实例。
   * @param table 表名。
   * @param column 列名。
   * @param definition 列定义。
   */
  private static async ensureColumn(store: relationalStore.RdbStore, table: string, column: string,
    definition: string): Promise<void> {
    const resultSet = await store.querySql(`PRAGMA table_info(${table})`);
    let exists = false;
    try {
      while (resultSet.goToNextRow()) {
        if (resultSet.getString(resultSet.getColumnIndex('name')) === column) {
          exists = true;
          break;
        }
      }
    } finally {
      resultSet.close();
    }
    if (!exists) {
      await store.executeSql(`ALTER TABLE ${table} ADD COLUMN ${column} ${definition}`);
    }
  }

  /**
   * 获取底层 RdbStore 供仓储访问。
   * @returns RdbStore 实例。
   */
  getStore(): relationalStore.RdbStore {
    return this.store;
  }
}
