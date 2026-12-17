import { describe, expect, it } from '@ohos/hypium';
import { TaskRepeat, TaskRule } from '../main/ets/domain/tasks/Task';
import {
  computeInitialDue,
  computeNextDueAfterRun,
  describeTaskSchedule,
  validateTaskRule
} from '../main/ets/domain/tasks/TaskSchedule';

export default function taskScheduleTest() {
  const now = new Date(2026, 11, 17, 10, 0, 0);
  const nowMs = now.getTime();

  describe('TaskSchedule', () => {
    it('computesOnceWithExplicitDayOffset', 0, () => {
      const rule = new TaskRule(TaskRepeat.ONCE, 9, 30, 1, 0);
      const due = computeInitialDue(rule, nowMs);
      expect(due.error).assertEqual('');
      const expected = new Date(2026, 11, 18, 9, 30, 0, 0).getTime();
      expect(due.dueAt).assertEqual(expected);
    });

    it('autoOnceUsesTomorrowWhenTimePassedToday', 0, () => {
      const passed = computeInitialDue(new TaskRule(TaskRepeat.ONCE, 9, 0, -1, 0), nowMs);
      expect(passed.dueAt).assertEqual(new Date(2026, 11, 18, 9, 0, 0, 0).getTime());
      const future = computeInitialDue(new TaskRule(TaskRepeat.ONCE, 11, 0, -1, 0), nowMs);
      expect(future.dueAt).assertEqual(new Date(2026, 11, 17, 11, 0, 0, 0).getTime());
    });

    it('rejectsPastExplicitOnceTime', 0, () => {
      const due = computeInitialDue(new TaskRule(TaskRepeat.ONCE, 9, 0, 0, 0), nowMs);
      expect(due.error.length > 0).assertTrue();
    });

    it('computesDailyTodayOrTomorrow', 0, () => {
      const today = computeInitialDue(new TaskRule(TaskRepeat.DAILY, 12, 15, -1, 0), nowMs);
      expect(today.dueAt).assertEqual(new Date(2026, 11, 17, 12, 15, 0, 0).getTime());
      const tomorrow = computeInitialDue(new TaskRule(TaskRepeat.DAILY, 8, 0, -1, 0), nowMs);
      expect(tomorrow.dueAt).assertEqual(new Date(2026, 11, 18, 8, 0, 0, 0).getTime());
    });

    it('computesWeeklySameDayOrNextWeek', 0, () => {
      const jsDay = now.getDay();
      const weekday = jsDay === 0 ? 7 : jsDay;
      const laterToday = computeInitialDue(new TaskRule(TaskRepeat.WEEKLY, 12, 0, -1, weekday), nowMs);
      expect(laterToday.dueAt).assertEqual(new Date(2026, 11, 17, 12, 0, 0, 0).getTime());
      const nextWeek = computeInitialDue(new TaskRule(TaskRepeat.WEEKLY, 9, 0, -1, weekday), nowMs);
      expect(nextWeek.dueAt).assertEqual(new Date(2026, 11, 24, 9, 0, 0, 0).getTime());
    });

    it('rejectsInvalidRules', 0, () => {
      expect(validateTaskRule(new TaskRule('monthly', 9, 0)).length > 0).assertTrue();
      expect(validateTaskRule(new TaskRule(TaskRepeat.DAILY, 24, 0)).length > 0).assertTrue();
      expect(validateTaskRule(new TaskRule(TaskRepeat.DAILY, 9, 60)).length > 0).assertTrue();
      expect(validateTaskRule(new TaskRule(TaskRepeat.ONCE, 9, 0, 400)).length > 0).assertTrue();
      expect(validateTaskRule(new TaskRule(TaskRepeat.WEEKLY, 9, 0, -1, 0)).length > 0).assertTrue();
      expect(validateTaskRule(new TaskRule(TaskRepeat.WEEKLY, 9, 0, -1, 7))).assertEqual('');
    });

    it('computesNextDueAfterRunForRepeatingTasks', 0, () => {
      const once = computeNextDueAfterRun(new TaskRule(TaskRepeat.ONCE, 9, 0, 1, 0), nowMs);
      expect(once.dueAt).assertEqual(0);
      expect(once.error).assertEqual('');
      const daily = computeNextDueAfterRun(new TaskRule(TaskRepeat.DAILY, 8, 0, -1, 0), nowMs);
      expect(daily.dueAt).assertEqual(new Date(2026, 11, 18, 8, 0, 0, 0).getTime());
    });

    it('describesSchedules', 0, () => {
      const dueAt = new Date(2026, 11, 17, 9, 5, 0, 0).getTime();
      expect(describeTaskSchedule(new TaskRule(TaskRepeat.DAILY, 9, 5), dueAt)).assertEqual('每天 09:05');
      expect(describeTaskSchedule(new TaskRule(TaskRepeat.WEEKLY, 17, 0, -1, 5), dueAt))
        .assertEqual('每周五 17:00');
      expect(describeTaskSchedule(new TaskRule(TaskRepeat.ONCE, 9, 5), dueAt))
        .assertEqual('单次 · 2026-12-17 09:05');
    });
  });
}
