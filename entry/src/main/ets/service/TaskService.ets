import { CancelToken, errorMessage } from '../common/CancelToken';
import { newId } from '../common/Ids';
import { formatDateTime } from '../common/TimeFormat';
import { isHttpUrl } from '../common/WebUrl';
import { ToolConfirmationHandler } from '../domain/agent/AgentRunner';
import { Task, TaskKind, TaskRepeat, TaskRule, TaskStatus } from '../domain/tasks/Task';
import { TaskRun, TaskRunStatus } from '../domain/tasks/TaskRun';
import { WatchSpec } from '../domain/watch/WatchModels';
import { WatchStore } from '../domain/watch/WatchPorts';
import { computeInitialDue, computeNextDueAfterRun, describeTaskSchedule } from '../domain/tasks/TaskSchedule';
import { TaskGateway } from '../domain/tasks/TaskGateway';
import {
  TaskRunExecutor,
  TaskRunOutcome,
  TaskRunOutcomeKind,
  TaskScheduler,
  TaskSessionCreator,
  TaskSessionDeleter,
  TaskStore
} from '../domain/tasks/TaskPorts';

const STALE_RUNNING_MS: number = 3 * 60 * 1000;
const SESSION_TITLE_GOAL_MAX: number = 18;
const WATCH_MAX_FAILURES: number = 3;
const WATCH_MAX_FEEDS: number = 5;

/**
 * 委托任务服务：创建、调度、抢占执行、暂停恢复、取消、重试与到期扫描。
 */
export class TaskService implements TaskGateway {
  private store: TaskStore;
  private scheduler: TaskScheduler;
  private executor: TaskRunExecutor;
  private createSession: TaskSessionCreator;
  private deleteSession: TaskSessionDeleter;
  private clock: () => number;
  private searchConfigured: () => Promise<boolean>;
  private watchStore: WatchStore | null;

  constructor(store: TaskStore, scheduler: TaskScheduler, executor: TaskRunExecutor,
    createSession: TaskSessionCreator, deleteSession: TaskSessionDeleter,
    clock: () => number = () => Date.now(),
    searchConfigured: () => Promise<boolean> = async () => false,
    watchStore: WatchStore | null = null) {
    this.store = store;
    this.scheduler = scheduler;
    this.executor = executor;
    this.createSession = createSession;
    this.deleteSession = deleteSession;
    this.clock = clock;
    this.searchConfigured = searchConfigured;
    this.watchStore = watchStore;
  }

  /**
   * 创建委托任务并安排系统提醒与后台工作。
   * @param goal 委托目标。
   * @param rule 触发规则。
   * @returns 面向模型的结果描述。
   */
  async createTask(goal: string, rule: TaskRule): Promise<string> {
    const now = this.clock();
    const due = computeInitialDue(rule, now);
    if (due.error.length > 0) {
      throw new Error(due.error);
    }
    const shortGoal = goal.length > SESSION_TITLE_GOAL_MAX ?
      `${goal.substring(0, SESSION_TITLE_GOAL_MAX)}…` : goal;
    const sessionId = await this.createSession(`委托 · ${shortGoal}`);
    const task = new Task(goal, rule, due.dueAt, sessionId);
    await this.store.insertTask(task);

    const reminderId = await this.scheduler.scheduleTask(task);
    if (reminderId >= 0) {
      task.reminderId = reminderId;
      task.updatedAt = this.clock();
      await this.store.updateTask(task);
    }
    await this.syncBackgroundWork();
    return `已创建委托任务，${describeTaskSchedule(task.rule, task.dueAt)} 触发。`;
  }

  /**
   * 创建每日关注任务并启用后台工作。
   * @param topic 关注主题。
   * @param spec 关注来源配置。
   * @param rule 每日触发规则。
   * @returns 面向模型的结果描述。
   */
  async createWatchTask(topic: string, spec: WatchSpec, rule: TaskRule): Promise<string> {
    const trimmedTopic = topic.trim();
    if (trimmedTopic.length === 0) {
      throw new Error('关注主题不能为空');
    }
    if (rule.repeat !== TaskRepeat.DAILY) {
      throw new Error('关注任务目前仅支持每天触发');
    }
    if (spec.feeds.length === 0 && spec.searchQuery.length === 0) {
      throw new Error('请至少提供一个 Feed 地址或搜索关键词');
    }
    if (spec.feeds.length > WATCH_MAX_FEEDS) {
      throw new Error(`Feed 地址最多 ${WATCH_MAX_FEEDS} 个`);
    }
    for (let i = 0; i < spec.feeds.length; i++) {
      if (!isHttpUrl(spec.feeds[i])) {
        throw new Error('Feed 地址不合法');
      }
    }
    if (spec.searchQuery.length > 0) {
      const configured = await this.searchConfigured();
      if (!configured) {
        throw new Error('尚未配置搜索服务，请在设置中配置搜索源或提供 Feed 地址');
      }
    }
    const now = this.clock();
    const due = computeInitialDue(rule, now);
    if (due.error.length > 0) {
      throw new Error(due.error);
    }
    const task = new Task(trimmedTopic, rule, due.dueAt, '');
    task.kind = TaskKind.WATCH;
    task.watchSpecJson = new WatchSpec(trimmedTopic, spec.feeds, spec.searchQuery).toJson();
    await this.store.insertTask(task);
    const reminderId = await this.scheduler.scheduleTask(task);
    if (reminderId >= 0) {
      task.reminderId = reminderId;
      task.updatedAt = this.clock();
      await this.store.updateTask(task);
    }
    await this.syncBackgroundWork();
    return `已创建每日关注任务，${describeTaskSchedule(task.rule, task.dueAt)} 获取并总结，` +
      `首次执行：${formatDateTime(task.dueAt)}。`;
  }

  /**
   * 生成任务状态的中文描述。
   * @param status 状态值。
   * @returns 中文标签。
   */
  private statusLabel(status: string): string {
    if (status === TaskStatus.SCHEDULED) {
      return '待触发';
    }
    if (status === TaskStatus.RUNNING) {
      return '执行中';
    }
    if (status === TaskStatus.WAITING_USER) {
      return '待确认';
    }
    if (status === TaskStatus.DONE) {
      return '已完成';
    }
    if (status === TaskStatus.FAILED) {
      return '失败';
    }
    return '已取消';
  }

  /**
   * 截断过长文本。
   * @param text 原文。
   * @param maxLength 最大字符数。
   * @returns 截断后的文本。
   */
  private truncate(text: string, maxLength: number): string {
    const singleLine = text.replace(/\s+/g, ' ').trim();
    return singleLine.length > maxLength ? `${singleLine.substring(0, maxLength)}…` : singleLine;
  }

  /**
   * 生成任务列表摘要供模型查询。
   * @returns 任务列表文本。
   */
  async listTasksSummary(): Promise<string> {
    const tasks = await this.store.listTasks();
    if (tasks.length === 0) {
      return '当前没有委托或关注任务。';
    }
    let out = `任务列表（共 ${tasks.length} 个）：\n`;
    for (let i = 0; i < tasks.length && i < 30; i++) {
      const task = tasks[i];
      const kindLabel = task.kind === TaskKind.WATCH ? '关注' : '委托';
      const resultText = task.lastError.length > 0 ? `错误：${this.truncate(task.lastError, 60)}` :
        (task.lastResult.length > 0 ? `结果：${this.truncate(task.lastResult, 60)}` : '暂无结果');
      const line = `- ID: ${task.id} | ${kindLabel} | ${this.statusLabel(task.status)} | ` +
        `${describeTaskSchedule(task.rule, task.dueAt)} | 目标：${this.truncate(task.goal, 40)} | ${resultText}\n`;
      if (out.length + line.length > 3500) {
        out += '…（其余任务已省略）';
        break;
      }
      out += line;
    }
    return out;
  }

  /**
   * 生成指定任务结果与关注摘要历史文本。
   * @param taskId 任务 ID。
   * @returns 任务结果文本。
   */
  async getTaskResultSummary(taskId: string): Promise<string> {
    const task = await this.requireTask(taskId);
    const kindLabel = task.kind === TaskKind.WATCH ? '关注' : '委托';
    let out = `任务 ID: ${task.id}\n类型: ${kindLabel}\n状态: ${this.statusLabel(task.status)}\n` +
      `触发规则: ${describeTaskSchedule(task.rule, task.dueAt)}\n目标: ${task.goal}\n`;
    if (task.lastError.length > 0) {
      out += `最近错误: ${task.lastError}\n`;
    }
    if (task.lastResult.length > 0) {
      out += `最近结果:\n${task.lastResult}\n`;
    } else if (task.lastError.length === 0) {
      out += '最近结果: 暂无\n';
    }
    if (task.kind === TaskKind.WATCH && this.watchStore !== null) {
      const runs: TaskRun[] = await this.watchStore.listRuns(taskId, 5);
      if (runs.length > 0) {
        out += '\n最近每日摘要记录:\n';
        for (let i = 0; i < runs.length; i++) {
          const run = runs[i];
          const statusText = run.status === TaskRunStatus.UPDATED ? `更新 ${run.newCount} 条` :
            (run.status === TaskRunStatus.FAILED ? '失败' : '无新内容');
          out += `- ${formatDateTime(run.startedAt)} | ${statusText}`;
          if (run.status === TaskRunStatus.FAILED && run.error.length > 0) {
            out += ` | ${this.truncate(run.error, 120)}`;
          }
          out += '\n';
          if (run.status === TaskRunStatus.UPDATED) {
            out += `${this.truncate(run.summary, 600)}\n`;
            for (let j = 0; j < run.sources.length && j < 5; j++) {
              if (run.sources[j].url.length > 0) {
                out += `  来源: ${run.sources[j].url}\n`;
              }
            }
          }
          if (out.length > 3600) {
            out += '…（记录已截断）';
            break;
          }
        }
      }
    }
    return out.length > 4000 ? `${out.substring(0, 4000)}…` : out;
  }

  /**
   * 取消尚未结束的任务。
   * @param taskId 任务 ID。
   */
  async cancelTask(taskId: string): Promise<void> {
    const task = await this.requireTask(taskId);
    if (task.status === TaskStatus.RUNNING) {
      throw new Error('任务正在执行，无法取消');
    }
    if (task.status === TaskStatus.DONE || task.status === TaskStatus.CANCELLED) {
      throw new Error('任务已结束，无法取消');
    }
    if (task.reminderId >= 0) {
      await this.scheduler.cancelReminder(task.reminderId);
      task.reminderId = -1;
    }
    task.status = TaskStatus.CANCELLED;
    task.lastError = '';
    task.claimToken = '';
    task.updatedAt = this.clock();
    await this.store.updateTask(task);
    await this.syncBackgroundWork();
  }

  /**
   * 立即执行已排期或失败的任务（自动暂停模式，遇确认工具转 waiting_user）。
   * @param taskId 任务 ID。
   */
  async runNow(taskId: string): Promise<void> {
    const task = await this.requireTask(taskId);
    if (task.status !== TaskStatus.SCHEDULED && task.status !== TaskStatus.FAILED) {
      throw new Error('当前状态不能立即执行');
    }
    const token = newId('claim');
    const now = this.clock();
    const previousReminderId = task.reminderId;
    const claimed = await this.store.claimManual(taskId, now, token);
    if (!claimed) {
      throw new Error('任务正在执行或状态已变化');
    }
    await this.executeClaimed(task, token, now, previousReminderId, false, true, null, false);
  }

  /**
   * 重试失败的任务。
   * @param taskId 任务 ID。
   */
  async retryTask(taskId: string): Promise<void> {
    const task = await this.requireTask(taskId);
    if (task.status !== TaskStatus.FAILED) {
      throw new Error('只有失败的任务可以重试');
    }
    await this.runNow(taskId);
  }

  /**
   * 恢复等待用户确认的任务，使用前台确认处理器继续执行。
   * @param taskId 任务 ID。
   * @param confirmHandler 前台确认处理器。
   */
  async resumeTask(taskId: string, confirmHandler: ToolConfirmationHandler): Promise<void> {
    const task = await this.requireTask(taskId);
    if (task.status !== TaskStatus.WAITING_USER) {
      throw new Error('当前任务不在等待确认状态');
    }
    const token = newId('claim');
    const now = this.clock();
    const previousReminderId = task.reminderId;
    const claimed = await this.store.claimResume(taskId, now, token);
    if (!claimed) {
      throw new Error('任务状态已变化或正在执行');
    }
    await this.executeClaimed(task, token, now, previousReminderId, true, false, confirmHandler, false);
  }

  /**
   * 删除终态或失败任务及其执行记录。
   * @param taskId 任务 ID。
   */
  async deleteTask(taskId: string): Promise<void> {
    const task = await this.requireTask(taskId);
    if (task.status !== TaskStatus.DONE && task.status !== TaskStatus.CANCELLED &&
      task.status !== TaskStatus.FAILED) {
      throw new Error('只有已结束或失败的任务可以删除');
    }
    await this.store.deleteTask(taskId);
    if (task.sessionId.length > 0) {
      try {
        await this.deleteSession(task.sessionId);
      } catch (err) {
      }
    }
  }

  /**
   * 应用回到前台时恢复陈旧任务、补跑到期任务并刷新调度。
   */
  async handleForeground(): Promise<void> {
    const now = this.clock();
    await this.store.resetStaleRunning(now - STALE_RUNNING_MS, now);
    await this.processDueTasks(false, 5);
    await this.syncBackgroundWork();
  }

  /**
   * 后台 WorkScheduler 唤醒周期入口。
   */
  async handleBackgroundWake(): Promise<void> {
    const now = this.clock();
    await this.store.resetStaleRunning(now - STALE_RUNNING_MS, now);
    await this.processDueTasks(true, 2);
    await this.syncBackgroundWork();
  }

  /**
   * 抢占并执行到期任务。
   * @param notify 是否发布系统通知。
   * @param maxTasks 本轮最多处理数量。
   */
  async processDueTasks(notify: boolean, maxTasks: number): Promise<void> {
    const now = this.clock();
    const due = await this.store.listDueScheduled(now, maxTasks);
    for (let i = 0; i < due.length; i++) {
      const token = newId('claim');
      const previousReminderId = due[i].reminderId;
      const claimed = await this.store.claimScheduled(due[i].id, now, token);
      if (!claimed) {
        continue;
      }
      await this.executeClaimed(due[i], token, now, previousReminderId, false, true, null, notify);
    }
  }

  /**
   * 执行已抢占的任务并写回结果与下一次调度。
   * @param task 任务对象。
   * @param token 抢占令牌。
   * @param now 当前时间。
   * @param previousReminderId 抢占前关联的系统提醒 ID。
   * @param resume 是否断点恢复。
   * @param pauseOnConfirmation 是否在确认处暂停。
   * @param confirmHandler 确认处理器。
   * @param notify 是否发布通知。
   */
  private async executeClaimed(task: Task, token: string, now: number, previousReminderId: number,
    resume: boolean, pauseOnConfirmation: boolean, confirmHandler: ToolConfirmationHandler | null,
    notify: boolean): Promise<void> {
    if (previousReminderId >= 0) {
      await this.scheduler.cancelReminder(previousReminderId);
    }
    task.status = TaskStatus.RUNNING;
    task.claimToken = token;
    task.reminderId = -1;
    task.lastRunAt = now;
    task.updatedAt = now;

    let outcome: TaskRunOutcome;
    try {
      outcome = await this.executor.execute(task, resume, pauseOnConfirmation, confirmHandler, new CancelToken());
    } catch (err) {
      outcome = new TaskRunOutcome(TaskRunOutcomeKind.FAILED, '', errorMessage(err as Object));
    }
    await this.applyOutcome(task, outcome, notify);
  }

  /**
   * 根据执行结果更新任务状态、调度与通知。
   * @param task 任务对象。
   * @param outcome 执行结果。
   * @param notify 是否发布通知。
   */
  private async applyOutcome(task: Task, outcome: TaskRunOutcome, notify: boolean): Promise<void> {
    const now = this.clock();
    task.runCount++;
    task.claimToken = '';
    task.reminderId = -1;
    task.updatedAt = now;

    if (outcome.kind === TaskRunOutcomeKind.PAUSED) {
      task.status = TaskStatus.WAITING_USER;
      task.lastResult = '等待用户确认后继续执行。';
      task.lastError = '';
      await this.store.updateTask(task);
      if (notify) {
        await this.scheduler.publishTaskNotice(task, '委托任务需要确认', '点击查看并处理待确认操作。');
      }
      await this.syncBackgroundWork();
      return;
    }

    if (outcome.kind === TaskRunOutcomeKind.CANCELLED) {
      task.status = TaskStatus.CANCELLED;
      task.lastResult = '';
      task.lastError = '执行已取消。';
      await this.store.updateTask(task);
      if (notify) {
        await this.scheduler.publishTaskNotice(task, '委托任务已取消', '点击查看任务。');
      }
      await this.syncBackgroundWork();
      return;
    }

    const isWatch = task.kind === TaskKind.WATCH;

    if (outcome.kind === TaskRunOutcomeKind.FAILED) {
      const errorText = outcome.error.length > 0 ? outcome.error : '任务执行失败';
      task.lastError = errorText;
      if (isWatch) {
        task.failureCount++;
        if (task.failureCount >= WATCH_MAX_FAILURES) {
          task.status = TaskStatus.FAILED;
          task.lastResult = '';
          await this.store.updateTask(task);
          if (notify) {
            await this.scheduler.publishTaskNotice(task, '关注任务连续失败', '请检查来源或模型配置后重试。');
          }
        } else {
          const nextFailure = computeNextDueAfterRun(task.rule, now);
          if (nextFailure.error.length > 0) {
            task.status = TaskStatus.FAILED;
          } else {
            task.status = TaskStatus.SCHEDULED;
            task.dueAt = nextFailure.dueAt;
            task.reminderId = await this.scheduler.scheduleTask(task);
          }
          await this.store.updateTask(task);
        }
        await this.syncBackgroundWork();
        return;
      }
      task.status = TaskStatus.FAILED;
      task.lastResult = '';
      await this.store.updateTask(task);
      if (notify) {
        await this.scheduler.publishTaskNotice(task, '委托任务执行失败', '点击查看并重试。');
      }
      await this.syncBackgroundWork();
      return;
    }

    task.failureCount = 0;
    task.lastResult = outcome.finalAnswer;
    task.lastError = '';
    if (task.rule.repeat === TaskRepeat.ONCE) {
      task.status = TaskStatus.DONE;
      await this.store.updateTask(task);
      if (notify) {
        if (isWatch) {
          if (outcome.newCount > 0) {
            await this.scheduler.publishTaskNotice(task, '今日关注日报已生成',
              `有 ${outcome.newCount} 条新内容，点击查看。`);
          }
        } else {
          await this.scheduler.publishTaskNotice(task, '委托任务已完成', '点击查看执行结果。');
        }
      }
    } else {
      const next = computeNextDueAfterRun(task.rule, now);
      if (next.error.length > 0) {
        task.status = TaskStatus.FAILED;
        task.lastResult = '';
        task.lastError = next.error;
        await this.store.updateTask(task);
        if (notify) {
          await this.scheduler.publishTaskNotice(task, isWatch ? '关注任务排期失败' : '委托任务执行失败',
            '点击查看并重试。');
        }
      } else {
        task.status = TaskStatus.SCHEDULED;
        task.dueAt = next.dueAt;
        task.reminderId = await this.scheduler.scheduleTask(task);
        await this.store.updateTask(task);
        if (notify) {
          if (isWatch) {
            if (outcome.newCount > 0) {
              await this.scheduler.publishTaskNotice(task, '今日关注日报已生成',
                `有 ${outcome.newCount} 条新内容，点击查看。`);
            }
          } else {
            await this.scheduler.publishTaskNotice(task, '委托任务已完成', '下一次已安排，点击查看结果。');
          }
        }
      }
    }
    await this.syncBackgroundWork();
  }

  /**
   * 按是否存在待触发任务启用或停用后台周期工作。
   */
  private async syncBackgroundWork(): Promise<void> {
    try {
      const count = await this.store.countScheduledTasks();
      await this.scheduler.setBackgroundWorkEnabled(count > 0);
    } catch (err) {
    }
  }

  /**
   * 读取任务，不存在时抛出错误。
   * @param taskId 任务 ID。
   * @returns 任务对象。
   */
  private async requireTask(taskId: string): Promise<Task> {
    const task = await this.store.getTask(taskId);
    if (task === null) {
      throw new Error('委托任务不存在');
    }
    return task;
  }
}
