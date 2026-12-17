import { CancelToken } from '../../common/CancelToken';
import { ToolConfirmationHandler } from '../agent/AgentRunner';
import { Task } from './Task';

/**
 * 任务运行结果类型。
 */
export enum TaskRunOutcomeKind {
  COMPLETED = 'completed',
  PAUSED = 'paused',
  FAILED = 'failed',
  CANCELLED = 'cancelled'
}

/**
 * 任务执行结果。
 */
export class TaskRunOutcome {
  kind: string;
  finalAnswer: string;
  error: string;
  newCount: number;

  constructor(kind: string, finalAnswer: string = '', error: string = '', newCount: number = 0) {
    this.kind = kind;
    this.finalAnswer = finalAnswer;
    this.error = error;
    this.newCount = newCount;
  }
}

/**
 * 任务执行器接口，便于服务层测试注入假实现。
 */
export interface TaskRunExecutor {
  /**
   * 执行一次已抢占的任务。
   * @param task 任务对象（已处于 running）。
   * @param resume 是否为等待确认后的恢复执行。
   * @param pauseOnConfirmation 遇到需确认工具时是否暂停而非询问。
   * @param confirmHandler 恢复执行时的确认处理器；自动暂停模式为 null。
   * @param cancelToken 取消令牌。
   * @returns 执行结果。
   */
  execute(task: Task, resume: boolean, pauseOnConfirmation: boolean,
    confirmHandler: ToolConfirmationHandler | null, cancelToken: CancelToken): Promise<TaskRunOutcome>;
}

/**
 * 任务持久化仓储接口。
 */
export interface TaskStore {
  insertTask(task: Task): Promise<void>;

  updateTask(task: Task): Promise<void>;

  getTask(taskId: string): Promise<Task | null>;

  listTasks(): Promise<Task[]>;

  listDueScheduled(now: number, limit: number): Promise<Task[]>;

  claimScheduled(taskId: string, now: number, token: string): Promise<boolean>;

  claimManual(taskId: string, now: number, token: string): Promise<boolean>;

  claimResume(taskId: string, now: number, token: string): Promise<boolean>;

  resetStaleRunning(staleBefore: number, now: number): Promise<void>;

  countScheduledTasks(): Promise<number>;

  deleteTask(taskId: string): Promise<void>;
}

/**
 * 系统级任务调度与通知接口。
 */
export interface TaskScheduler {
  /**
   * 为任务发布系统提醒（用于精确时间提示与点击入口）。
   * @param task 任务。
   * @returns 提醒 ID，失败返回 -1。
   */
  scheduleTask(task: Task): Promise<number>;

  /**
   * 取消系统提醒。
   * @param reminderId 提醒 ID。
   */
  cancelReminder(reminderId: number): Promise<void>;

  /**
   * 启用或停用后台周期唤醒工作。
   * @param enabled 是否存在待触发任务。
   */
  setBackgroundWorkEnabled(enabled: boolean): Promise<void>;

  /**
   * 发布任务状态通知（后台完成/等待确认/失败时告知用户）。
   * @param task 任务。
   * @param title 通知标题（不含敏感细节）。
   * @param text 通知正文（不含敏感细节）。
   */
  publishTaskNotice(task: Task, title: string, text: string): Promise<void>;
}

export type TaskSessionCreator = (title: string) => Promise<string>;

export type TaskSessionDeleter = (sessionId: string) => Promise<void>;
