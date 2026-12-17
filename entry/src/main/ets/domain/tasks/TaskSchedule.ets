import { formatDateTime, pad2 } from '../../common/TimeFormat';
import { TaskRepeat, TaskRule } from './Task';

const WEEKDAY_NAMES: string[] = ['一', '二', '三', '四', '五', '六', '日'];

/**
 * 触发时间计算结果；error 非空表示规则不合法或时间已过去。
 */
export class DueComputation {
  dueAt: number;
  error: string;

  constructor(dueAt: number = 0, error: string = '') {
    this.dueAt = dueAt;
    this.error = error;
  }
}

/**
 * 校验触发规则字段。
 * @param rule 触发规则。
 * @returns 错误描述，空字符串表示合法。
 */
export function validateTaskRule(rule: TaskRule): string {
  if (rule.repeat !== TaskRepeat.ONCE && rule.repeat !== TaskRepeat.DAILY && rule.repeat !== TaskRepeat.WEEKLY) {
    return 'repeat 必须是 once、daily 或 weekly';
  }
  if (!Number.isInteger(rule.hour) || rule.hour < 0 || rule.hour > 23) {
    return 'hour 必须是 0 到 23 的整数';
  }
  if (!Number.isInteger(rule.minute) || rule.minute < 0 || rule.minute > 59) {
    return 'minute 必须是 0 到 59 的整数';
  }
  if (rule.repeat === TaskRepeat.ONCE) {
    if (!Number.isInteger(rule.dayOffset) || rule.dayOffset < -1 || rule.dayOffset > 365) {
      return 'dayOffset 必须是 -1（自动）或 0 到 365 的整数';
    }
  }
  if (rule.repeat === TaskRepeat.WEEKLY) {
    if (!Number.isInteger(rule.weekday) || rule.weekday < 1 || rule.weekday > 7) {
      return 'weekly 任务需要 weekday（1 到 7，1 表示周一）';
    }
  }
  return '';
}

/**
 * 判断目标时间是否晚于当前时间。
 * @param target 目标时间。
 * @param nowMs 当前时间戳。
 * @returns 晚于当前时间返回 true。
 */
function isFuture(target: Date, nowMs: number): boolean {
  return target.getTime() > nowMs;
}

/**
 * 计算单次任务的首次触发时间。
 * @param rule 规则。
 * @param nowMs 当前时间。
 * @returns 计算结果。
 */
function computeOnceDue(rule: TaskRule, nowMs: number): DueComputation {
  const now = new Date(nowMs);
  if (rule.dayOffset < 0) {
    let target = new Date(now.getFullYear(), now.getMonth(), now.getDate(), rule.hour, rule.minute, 0, 0);
    if (!isFuture(target, nowMs)) {
      target = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1, rule.hour, rule.minute, 0, 0);
    }
    return new DueComputation(target.getTime(), '');
  }
  const target = new Date(now.getFullYear(), now.getMonth(), now.getDate() + rule.dayOffset,
    rule.hour, rule.minute, 0, 0);
  if (!isFuture(target, nowMs)) {
    return new DueComputation(0, '指定的委托时间已经过去，请选择未来的时间');
  }
  return new DueComputation(target.getTime(), '');
}

/**
 * 计算每日任务的触发时间。
 * @param rule 规则。
 * @param nowMs 当前时间。
 * @returns 计算结果。
 */
function computeDailyDue(rule: TaskRule, nowMs: number): DueComputation {
  const now = new Date(nowMs);
  let target = new Date(now.getFullYear(), now.getMonth(), now.getDate(), rule.hour, rule.minute, 0, 0);
  if (!isFuture(target, nowMs)) {
    target = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1, rule.hour, rule.minute, 0, 0);
  }
  return new DueComputation(target.getTime(), '');
}

/**
 * 计算每周任务的触发时间。
 * @param rule 规则。
 * @param nowMs 当前时间。
 * @returns 计算结果。
 */
function computeWeeklyDue(rule: TaskRule, nowMs: number): DueComputation {
  const now = new Date(nowMs);
  const jsDay = now.getDay();
  const currentWeekday = jsDay === 0 ? 7 : jsDay;
  let diff = rule.weekday - currentWeekday;
  if (diff < 0) {
    diff += 7;
  }
  let target = new Date(now.getFullYear(), now.getMonth(), now.getDate() + diff,
    rule.hour, rule.minute, 0, 0);
  if (!isFuture(target, nowMs)) {
    target = new Date(now.getFullYear(), now.getMonth(), now.getDate() + diff + 7,
      rule.hour, rule.minute, 0, 0);
  }
  return new DueComputation(target.getTime(), '');
}

/**
 * 计算任务创建时的首次触发时间。
 * @param rule 触发规则。
 * @param nowMs 当前时间戳。
 * @returns 触发时间或错误。
 */
export function computeInitialDue(rule: TaskRule, nowMs: number): DueComputation {
  const validation = validateTaskRule(rule);
  if (validation.length > 0) {
    return new DueComputation(0, validation);
  }
  if (rule.repeat === TaskRepeat.ONCE) {
    return computeOnceDue(rule, nowMs);
  }
  if (rule.repeat === TaskRepeat.DAILY) {
    return computeDailyDue(rule, nowMs);
  }
  return computeWeeklyDue(rule, nowMs);
}

/**
 * 重复任务完成一次后，计算下一次触发时间。
 * @param rule 触发规则。
 * @param nowMs 当前时间戳。
 * @returns 下一次触发时间；单次任务返回 dueAt=0 且无错误。
 */
export function computeNextDueAfterRun(rule: TaskRule, nowMs: number): DueComputation {
  if (rule.repeat === TaskRepeat.ONCE) {
    return new DueComputation(0, '');
  }
  const validation = validateTaskRule(rule);
  if (validation.length > 0) {
    return new DueComputation(0, validation);
  }
  if (rule.repeat === TaskRepeat.DAILY) {
    return computeDailyDue(rule, nowMs);
  }
  return computeWeeklyDue(rule, nowMs);
}

/**
 * 生成供界面与提示使用的触发规则描述。
 * @param rule 触发规则。
 * @param dueAt 当前触发时间戳。
 * @returns 可读描述。
 */
export function describeTaskSchedule(rule: TaskRule, dueAt: number): string {
  if (rule.repeat === TaskRepeat.DAILY) {
    return `每天 ${pad2(rule.hour)}:${pad2(rule.minute)}`;
  }
  if (rule.repeat === TaskRepeat.WEEKLY) {
    const weekIndex = rule.weekday >= 1 && rule.weekday <= 7 ? rule.weekday - 1 : 0;
    return `每周${WEEKDAY_NAMES[weekIndex]} ${pad2(rule.hour)}:${pad2(rule.minute)}`;
  }
  return `单次 · ${formatDateTime(dueAt)}`;
}
