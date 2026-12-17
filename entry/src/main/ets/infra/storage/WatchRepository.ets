import { relationalStore } from '@kit.ArkData';
import { TaskRun, parseRunSources, serializeRunSources } from '../../domain/tasks/TaskRun';
import { WatchItem } from '../../domain/watch/WatchModels';
import { WatchStore } from '../../domain/watch/WatchPorts';
import { Database } from './Database';

/**
 * 关注任务状态：已见条目、时间游标与每日摘要历史。
 */
export class WatchRepository implements WatchStore {
  private db: Database;

  constructor(db: Database) {
    this.db = db;
  }

  async getCursor(taskId: string): Promise<number> {
    const args: relationalStore.ValueType[] = [taskId];
    const resultSet = await this.db.getStore().querySql(
      'SELECT cursor_at FROM task_watch_state WHERE task_id = ?', args
    );
    try {
      if (resultSet.goToNextRow()) {
        return resultSet.getLong(resultSet.getColumnIndex('cursor_at'));
      }
      return -1;
    } finally {
      resultSet.close();
    }
  }

  async setCursor(taskId: string, cursorAt: number, updatedAt: number): Promise<void> {
    const args: relationalStore.ValueType[] = [taskId, cursorAt, updatedAt];
    await this.db.getStore().executeSql(
      'INSERT OR REPLACE INTO task_watch_state(task_id, cursor_at, updated_at) VALUES (?, ?, ?)', args
    );
  }

  async listSeenKeys(taskId: string): Promise<string[]> {
    const args: relationalStore.ValueType[] = [taskId];
    const resultSet = await this.db.getStore().querySql(
      'SELECT item_key FROM task_seen_items WHERE task_id = ?', args
    );
    const keys: string[] = [];
    try {
      while (resultSet.goToNextRow()) {
        keys.push(resultSet.getString(resultSet.getColumnIndex('item_key')));
      }
    } finally {
      resultSet.close();
    }
    return keys;
  }

  async markSeen(taskId: string, items: WatchItem[], seenAt: number): Promise<void> {
    for (let i = 0; i < items.length; i++) {
      const item = items[i];
      const args: relationalStore.ValueType[] = [
        taskId, item.key, item.title, item.url, item.publishedAt, seenAt
      ];
      await this.db.getStore().executeSql(
        'INSERT OR REPLACE INTO task_seen_items(task_id, item_key, title, url, published_at, seen_at) ' +
          'VALUES (?, ?, ?, ?, ?, ?)',
        args
      );
    }
  }

  async insertRun(run: TaskRun): Promise<void> {
    const args: relationalStore.ValueType[] = [
      run.id,
      run.taskId,
      run.startedAt,
      run.finishedAt,
      run.status,
      run.newCount,
      run.summary,
      serializeRunSources(run.sources),
      run.error
    ];
    await this.db.getStore().executeSql(
      'INSERT INTO task_runs(id, task_id, started_at, finished_at, status, new_count, summary, ' +
        'sources_json, error) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
      args
    );
  }

  async listRuns(taskId: string, limit: number): Promise<TaskRun[]> {
    const args: relationalStore.ValueType[] = [taskId, limit];
    const resultSet = await this.db.getStore().querySql(
      'SELECT id, task_id, started_at, finished_at, status, new_count, summary, sources_json, error ' +
        'FROM task_runs WHERE task_id = ? ORDER BY started_at DESC LIMIT ?',
      args
    );
    const runs: TaskRun[] = [];
    try {
      while (resultSet.goToNextRow()) {
        const run = new TaskRun(resultSet.getString(resultSet.getColumnIndex('task_id')));
        run.id = resultSet.getString(resultSet.getColumnIndex('id'));
        run.startedAt = resultSet.getLong(resultSet.getColumnIndex('started_at'));
        run.finishedAt = resultSet.getLong(resultSet.getColumnIndex('finished_at'));
        run.status = resultSet.getString(resultSet.getColumnIndex('status'));
        run.newCount = resultSet.getLong(resultSet.getColumnIndex('new_count'));
        run.summary = resultSet.getString(resultSet.getColumnIndex('summary'));
        run.sources = parseRunSources(resultSet.getString(resultSet.getColumnIndex('sources_json')));
        run.error = resultSet.getString(resultSet.getColumnIndex('error'));
        runs.push(run);
      }
    } finally {
      resultSet.close();
    }
    return runs;
  }

  async prune(taskId: string, seenBefore: number, keepRuns: number): Promise<void> {
    const seenArgs: relationalStore.ValueType[] = [taskId, seenBefore];
    await this.db.getStore().executeSql(
      'DELETE FROM task_seen_items WHERE task_id = ? AND seen_at < ?', seenArgs
    );
    const runArgs: relationalStore.ValueType[] = [taskId, taskId, keepRuns];
    await this.db.getStore().executeSql(
      'DELETE FROM task_runs WHERE task_id = ? AND id NOT IN ' +
        '(SELECT id FROM task_runs WHERE task_id = ? ORDER BY started_at DESC LIMIT ?)',
      runArgs
    );
  }
}
