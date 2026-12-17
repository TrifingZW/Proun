import { newId } from '../../common/Ids';

export enum TaskStatus {
  SCHEDULED = 'scheduled',
  RUNNING = 'running',
  WAITING_USER = 'waiting_user',
  DONE = 'done',
  FAILED = 'failed',
  CANCELLED = 'cancelled'
}

export enum TaskRepeat {
  ONCE = 'once',
  DAILY = 'daily',
  WEEKLY = 'weekly'
}

export enum TaskKind {
  DELEGATE = 'delegate',
  WATCH = 'watch'
}

/**
 * 委托任务的触发规则。时间均为设备本地时间。
 */
export class TaskRule {
  repeat: string;
  hour: number;
  minute: number;
  dayOffset: number;
  weekday: number;

  constructor(repeat: string, hour: number, minute: number, dayOffset: number = -1, weekday: number = 0) {
    this.repeat = repeat;
    this.hour = hour;
    this.minute = minute;
    this.dayOffset = dayOffset;
    this.weekday = weekday;
  }
}

/**
 * 用户委托给 Proun 的持久化定时任务。
 */
export class Task {
  id: string;
  goal: string;
  kind: string;
  watchSpecJson: string;
  failureCount: number;
  rule: TaskRule;
  dueAt: number;
  status: string;
  sessionId: string;
  reminderId: number;
  claimToken: string;
  lastResult: string;
  lastError: string;
  createdAt: number;
  updatedAt: number;
  lastRunAt: number;
  runCount: number;

  constructor(goal: string, rule: TaskRule, dueAt: number, sessionId: string) {
    this.id = newId('task');
    this.goal = goal;
    this.kind = TaskKind.DELEGATE;
    this.watchSpecJson = '';
    this.failureCount = 0;
    this.rule = rule;
    this.dueAt = dueAt;
    this.status = TaskStatus.SCHEDULED;
    this.sessionId = sessionId;
    this.reminderId = -1;
    this.claimToken = '';
    this.lastResult = '';
    this.lastError = '';
    const now = Date.now();
    this.createdAt = now;
    this.updatedAt = now;
    this.lastRunAt = 0;
    this.runCount = 0;
  }
}
