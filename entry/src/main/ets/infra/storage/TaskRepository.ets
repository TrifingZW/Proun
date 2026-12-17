import { relationalStore } from '@kit.ArkData';
import { Task, TaskRule, TaskStatus } from '../../domain/tasks/Task';
import { TaskStore } from '../../domain/tasks/TaskPorts';
import { Database } from './Database';

const TASK_COLUMNS: string = 'id, goal, kind, watch_spec_json, failure_count, repeat_type, hour, minute, ' +
  'day_offset, weekday, due_at, status, session_id, reminder_id, claim_token, last_result, last_error, ' +
  'created_at, updated_at, last_run_at, run_count';

/**
 * 委托任务持久化仓储。
 */
export class TaskRepository implements TaskStore {
  private db: Database;

  constructor(db: Database) {
    this.db = db;
  }

  /**
   * 将查询行映射为任务对象。
   * @param resultSet 结果集（当前行）。
   * @returns 任务对象。
   */
  private readTask(resultSet: relationalStore.ResultSet): Task {
    const repeat = resultSet.getString(resultSet.getColumnIndex('repeat_type'));
    const hour = resultSet.getLong(resultSet.getColumnIndex('hour'));
    const minute = resultSet.getLong(resultSet.getColumnIndex('minute'));
    const dayOffset = resultSet.getLong(resultSet.getColumnIndex('day_offset'));
    const weekday = resultSet.getLong(resultSet.getColumnIndex('weekday'));
    const rule = new TaskRule(repeat, hour, minute, dayOffset, weekday);
    const task = new Task(resultSet.getString(resultSet.getColumnIndex('goal')), rule,
      resultSet.getLong(resultSet.getColumnIndex('due_at')),
      resultSet.getString(resultSet.getColumnIndex('session_id')));
    task.id = resultSet.getString(resultSet.getColumnIndex('id'));
    task.kind = resultSet.getString(resultSet.getColumnIndex('kind'));
    task.watchSpecJson = resultSet.getString(resultSet.getColumnIndex('watch_spec_json'));
    task.failureCount = resultSet.getLong(resultSet.getColumnIndex('failure_count'));
    task.status = resultSet.getString(resultSet.getColumnIndex('status'));
    task.reminderId = resultSet.getLong(resultSet.getColumnIndex('reminder_id'));
    task.claimToken = resultSet.getString(resultSet.getColumnIndex('claim_token'));
    task.lastResult = resultSet.getString(resultSet.getColumnIndex('last_result'));
    task.lastError = resultSet.getString(resultSet.getColumnIndex('last_error'));
    task.createdAt = resultSet.getLong(resultSet.getColumnIndex('created_at'));
    task.updatedAt = resultSet.getLong(resultSet.getColumnIndex('updated_at'));
    task.lastRunAt = resultSet.getLong(resultSet.getColumnIndex('last_run_at'));
    task.runCount = resultSet.getLong(resultSet.getColumnIndex('run_count'));
    return task;
  }

  async insertTask(task: Task): Promise<void> {
    const args: relationalStore.ValueType[] = [
      task.id,
      task.goal,
      task.kind,
      task.watchSpecJson,
      task.failureCount,
      task.rule.repeat,
      task.rule.hour,
      task.rule.minute,
      task.rule.dayOffset,
      task.rule.weekday,
      task.dueAt,
      task.status,
      task.sessionId,
      task.reminderId,
      task.claimToken,
      task.lastResult,
      task.lastError,
      task.createdAt,
      task.updatedAt,
      task.lastRunAt,
      task.runCount
    ];
    await this.db.getStore().executeSql(
      `INSERT INTO tasks(${TASK_COLUMNS}) VALUES ` +
        `(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
      args
    );
  }

  async updateTask(task: Task): Promise<void> {
    const args: relationalStore.ValueType[] = [
      task.goal,
      task.kind,
      task.watchSpecJson,
      task.failureCount,
      task.rule.repeat,
      task.rule.hour,
      task.rule.minute,
      task.rule.dayOffset,
      task.rule.weekday,
      task.dueAt,
      task.status,
      task.sessionId,
      task.reminderId,
      task.claimToken,
      task.lastResult,
      task.lastError,
      task.createdAt,
      task.updatedAt,
      task.lastRunAt,
      task.runCount,
      task.id
    ];
    await this.db.getStore().executeSql(
      'UPDATE tasks SET goal = ?, kind = ?, watch_spec_json = ?, failure_count = ?, repeat_type = ?, ' +
        'hour = ?, minute = ?, day_offset = ?, weekday = ?, due_at = ?, status = ?, session_id = ?, ' +
        'reminder_id = ?, claim_token = ?, last_result = ?, last_error = ?, created_at = ?, updated_at = ?, ' +
        'last_run_at = ?, run_count = ? WHERE id = ?',
      args
    );
  }

  async getTask(taskId: string): Promise<Task | null> {
    const args: relationalStore.ValueType[] = [taskId];
    const resultSet = await this.db.getStore().querySql(
      `SELECT ${TASK_COLUMNS} FROM tasks WHERE id = ?`, args
    );
    try {
      if (resultSet.goToNextRow()) {
        return this.readTask(resultSet);
      }
      return null;
    } finally {
      resultSet.close();
    }
  }

  async listTasks(): Promise<Task[]> {
    const resultSet = await this.db.getStore().querySql(
      `SELECT ${TASK_COLUMNS} FROM tasks ORDER BY CASE status ` +
        `WHEN 'running' THEN 0 WHEN 'waiting_user' THEN 1 WHEN 'scheduled' THEN 2 ` +
        `WHEN 'failed' THEN 3 WHEN 'done' THEN 4 ELSE 5 END ASC, due_at ASC, updated_at DESC`
    );
    const tasks: Task[] = [];
    try {
      while (resultSet.goToNextRow()) {
        tasks.push(this.readTask(resultSet));
      }
    } finally {
      resultSet.close();
    }
    return tasks;
  }

  async listDueScheduled(now: number, limit: number): Promise<Task[]> {
    const args: relationalStore.ValueType[] = [TaskStatus.SCHEDULED, now, limit];
    const resultSet = await this.db.getStore().querySql(
      `SELECT ${TASK_COLUMNS} FROM tasks WHERE status = ? AND due_at <= ? ORDER BY due_at ASC LIMIT ?`,
      args
    );
    const tasks: Task[] = [];
    try {
      while (resultSet.goToNextRow()) {
        tasks.push(this.readTask(resultSet));
      }
    } finally {
      resultSet.close();
    }
    return tasks;
  }

  /**
   * 构建抢占成功后的更新字段。
   * @param token 抢占令牌。
   * @param now 当前时间。
   * @returns 更新字段。
   */
  private claimValues(token: string, now: number): relationalStore.ValuesBucket {
    const values: relationalStore.ValuesBucket = {
      'status': TaskStatus.RUNNING,
      'claim_token': token,
      'reminder_id': -1,
      'updated_at': now,
      'last_run_at': now
    };
    return values;
  }

  async claimScheduled(taskId: string, now: number, token: string): Promise<boolean> {
    const predicates = new relationalStore.RdbPredicates('tasks');
    predicates.equalTo('id', taskId).and().equalTo('status', TaskStatus.SCHEDULED)
      .and().lessThanOrEqualTo('due_at', now);
    const rows = await this.db.getStore().update(this.claimValues(token, now), predicates);
    return rows === 1;
  }

  async claimManual(taskId: string, now: number, token: string): Promise<boolean> {
    const predicates = new relationalStore.RdbPredicates('tasks');
    const allowed: relationalStore.ValueType[] = [TaskStatus.SCHEDULED, TaskStatus.FAILED];
    predicates.equalTo('id', taskId).and().in('status', allowed);
    const rows = await this.db.getStore().update(this.claimValues(token, now), predicates);
    return rows === 1;
  }

  async claimResume(taskId: string, now: number, token: string): Promise<boolean> {
    const predicates = new relationalStore.RdbPredicates('tasks');
    predicates.equalTo('id', taskId).and().equalTo('status', TaskStatus.WAITING_USER);
    const rows = await this.db.getStore().update(this.claimValues(token, now), predicates);
    return rows === 1;
  }

  async resetStaleRunning(staleBefore: number, now: number): Promise<void> {
    const args: relationalStore.ValueType[] = [TaskStatus.FAILED, '任务执行中断，请重试。', now,
      TaskStatus.RUNNING, staleBefore];
    await this.db.getStore().executeSql(
      'UPDATE tasks SET status = ?, last_error = ?, claim_token = \'\', reminder_id = -1, updated_at = ? ' +
        'WHERE status = ? AND updated_at < ?',
      args
    );
  }

  async countScheduledTasks(): Promise<number> {
    const resultSet = await this.db.getStore().querySql(
      'SELECT COUNT(*) AS total FROM tasks WHERE status = ?', [TaskStatus.SCHEDULED]
    );
    try {
      if (resultSet.goToNextRow()) {
        return resultSet.getLong(resultSet.getColumnIndex('total'));
      }
      return 0;
    } finally {
      resultSet.close();
    }
  }

  async deleteTask(taskId: string): Promise<void> {
    const args: relationalStore.ValueType[] = [taskId];
    await this.db.getStore().executeSql('DELETE FROM task_runs WHERE task_id = ?', args);
    await this.db.getStore().executeSql('DELETE FROM task_seen_items WHERE task_id = ?', args);
    await this.db.getStore().executeSql('DELETE FROM task_watch_state WHERE task_id = ?', args);
    await this.db.getStore().executeSql('DELETE FROM tasks WHERE id = ?', args);
  }
}
