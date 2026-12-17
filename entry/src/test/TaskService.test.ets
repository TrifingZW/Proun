import { describe, expect, it } from '@ohos/hypium';
import { CancelToken } from '../main/ets/common/CancelToken';
import { ToolConfirmationHandler } from '../main/ets/domain/agent/AgentRunner';
import { ToolCall } from '../main/ets/domain/models/ChatMessage';
import { Task, TaskKind, TaskRepeat, TaskRule, TaskStatus } from '../main/ets/domain/tasks/Task';
import { TaskRun, TaskRunSource, TaskRunStatus } from '../main/ets/domain/tasks/TaskRun';
import { WatchItem, WatchSpec } from '../main/ets/domain/watch/WatchModels';
import { WatchStore } from '../main/ets/domain/watch/WatchPorts';
import {
  TaskRunExecutor,
  TaskRunOutcome,
  TaskRunOutcomeKind,
  TaskScheduler,
  TaskStore
} from '../main/ets/domain/tasks/TaskPorts';
import { TaskService } from '../main/ets/service/TaskService';

class FakeClock {
  now: number;
  constructor(now: number) {
    this.now = now;
  }
}

class FakeTaskStore implements TaskStore {
  tasks: Task[] = [];
  private claim(task: Task, token: string, now: number): void {
    task.status = TaskStatus.RUNNING;
    task.claimToken = token;
    task.reminderId = -1;
    task.updatedAt = now;
    task.lastRunAt = now;
  }

  async insertTask(task: Task): Promise<void> {
    this.tasks.push(task);
  }

  async updateTask(task: Task): Promise<void> {
  }

  async getTask(taskId: string): Promise<Task | null> {
    for (let i = 0; i < this.tasks.length; i++) {
      if (this.tasks[i].id === taskId) {
        return this.tasks[i];
      }
    }
    return null;
  }

  async listTasks(): Promise<Task[]> {
    return this.tasks.slice();
  }

  async listDueScheduled(now: number, limit: number): Promise<Task[]> {
    const due: Task[] = [];
    for (let i = 0; i < this.tasks.length; i++) {
      const task = this.tasks[i];
      if (task.status === TaskStatus.SCHEDULED && task.dueAt <= now) {
        due.push(task);
      }
    }
    due.sort((a: Task, b: Task) => a.dueAt - b.dueAt);
    return due.slice(0, limit);
  }

  async claimScheduled(taskId: string, now: number, token: string): Promise<boolean> {
    const task = await this.getTask(taskId);
    if (task === null || task.status !== TaskStatus.SCHEDULED || task.dueAt > now) {
      return false;
    }
    this.claim(task, token, now);
    return true;
  }

  async claimManual(taskId: string, now: number, token: string): Promise<boolean> {
    const task = await this.getTask(taskId);
    if (task === null || (task.status !== TaskStatus.SCHEDULED && task.status !== TaskStatus.FAILED)) {
      return false;
    }
    this.claim(task, token, now);
    return true;
  }

  async claimResume(taskId: string, now: number, token: string): Promise<boolean> {
    const task = await this.getTask(taskId);
    if (task === null || task.status !== TaskStatus.WAITING_USER) {
      return false;
    }
    this.claim(task, token, now);
    return true;
  }

  async resetStaleRunning(staleBefore: number, now: number): Promise<void> {
    for (let i = 0; i < this.tasks.length; i++) {
      const task = this.tasks[i];
      if (task.status === TaskStatus.RUNNING && task.updatedAt < staleBefore) {
        task.status = TaskStatus.FAILED;
        task.lastError = '任务执行中断，请重试。';
        task.claimToken = '';
        task.reminderId = -1;
        task.updatedAt = now;
      }
    }
  }

  async countScheduledTasks(): Promise<number> {
    let count = 0;
    for (let i = 0; i < this.tasks.length; i++) {
      if (this.tasks[i].status === TaskStatus.SCHEDULED) {
        count++;
      }
    }
    return count;
  }

  async deleteTask(taskId: string): Promise<void> {
    const remaining: Task[] = [];
    for (let i = 0; i < this.tasks.length; i++) {
      if (this.tasks[i].id !== taskId) {
        remaining.push(this.tasks[i]);
      }
    }
    this.tasks = remaining;
  }
}

class FakeTaskScheduler implements TaskScheduler {
  nextReminderId: number = 100;
  scheduleCalls: number = 0;
  cancelledIds: number[] = [];
  workEnabled: boolean = false;
  notices: string[] = [];

  async scheduleTask(task: Task): Promise<number> {
    if (task.kind === TaskKind.WATCH) {
      return -1;
    }
    this.scheduleCalls++;
    return this.nextReminderId++;
  }

  async cancelReminder(reminderId: number): Promise<void> {
    this.cancelledIds.push(reminderId);
  }

  async setBackgroundWorkEnabled(enabled: boolean): Promise<void> {
    this.workEnabled = enabled;
  }

  async publishTaskNotice(task: Task, title: string, text: string): Promise<void> {
    this.notices.push(title);
  }
}

class FakeTaskExecutor implements TaskRunExecutor {
  outcomes: TaskRunOutcome[] = [];
  defaultOutcome: TaskRunOutcome = new TaskRunOutcome(TaskRunOutcomeKind.COMPLETED, '完成结果', '');
  calls: number = 0;
  lastResume: boolean = false;
  lastPauseOnConfirmation: boolean = false;
  lastHandlerProvided: boolean = false;

  async execute(task: Task, resume: boolean, pauseOnConfirmation: boolean,
    confirmHandler: ToolConfirmationHandler | null, cancelToken: CancelToken): Promise<TaskRunOutcome> {
    this.calls++;
    this.lastResume = resume;
    this.lastPauseOnConfirmation = pauseOnConfirmation;
    this.lastHandlerProvided = confirmHandler !== null;
    if (this.outcomes.length > 0) {
      const outcome = this.outcomes[0];
      this.outcomes.shift();
      return outcome;
    }
    return this.defaultOutcome;
  }
}

class DummyConfirmHandler implements ToolConfirmationHandler {
  async confirm(toolCall: ToolCall, cancelToken: CancelToken): Promise<boolean> {
    return true;
  }
}

class SummaryWatchStore implements WatchStore {
  runs: TaskRun[] = [];

  async getCursor(taskId: string): Promise<number> {
    return -1;
  }

  async setCursor(taskId: string, cursorAt: number, updatedAt: number): Promise<void> {
  }

  async listSeenKeys(taskId: string): Promise<string[]> {
    return [];
  }

  async markSeen(taskId: string, items: WatchItem[], seenAt: number): Promise<void> {
  }

  async insertRun(run: TaskRun): Promise<void> {
    this.runs.push(run);
  }

  async listRuns(taskId: string, limit: number): Promise<TaskRun[]> {
    const result: TaskRun[] = [];
    for (let i = 0; i < this.runs.length && result.length < limit; i++) {
      if (this.runs[i].taskId === taskId) {
        result.push(this.runs[i]);
      }
    }
    return result;
  }

  async prune(taskId: string, seenBefore: number, keepRuns: number): Promise<void> {
  }
}

class TestHarness {
  clock: FakeClock;
  store: FakeTaskStore;
  scheduler: FakeTaskScheduler;
  executor: FakeTaskExecutor;
  service: TaskService;
  sessionTitles: string[] = [];
  deletedSessions: string[] = [];
  private sessionCounter: number = 0;
  searchConfigured: boolean = true;

  constructor(nowMs: number, watchStore: WatchStore | null = null) {
    this.clock = new FakeClock(nowMs);
    this.store = new FakeTaskStore();
    this.scheduler = new FakeTaskScheduler();
    this.executor = new FakeTaskExecutor();
    const sessionTitles = this.sessionTitles;
    const deletedSessions = this.deletedSessions;
    const createSession = async (title: string): Promise<string> => {
      this.sessionCounter++;
      sessionTitles.push(title);
      return `ses_task_${this.sessionCounter}`;
    };
    const deleteSession = async (sessionId: string): Promise<void> => {
      deletedSessions.push(sessionId);
    };
    const harness = this;
    this.service = new TaskService(this.store, this.scheduler, this.executor, createSession, deleteSession,
      () => this.clock.now, async () => harness.searchConfigured, watchStore);
  }

  addTask(rule: TaskRule, dueAt: number, status: string, reminderId: number = -1): Task {
    const task = new Task('执行委托目标', rule, dueAt, 'ses_existing');
    task.status = status;
    task.reminderId = reminderId;
    this.store.tasks.push(task);
    return task;
  }

  addWatchTask(rule: TaskRule, dueAt: number, status: string, reminderId: number = -1): Task {
    const task = new Task('AI 行业新闻', rule, dueAt, '');
    task.kind = TaskKind.WATCH;
    task.status = status;
    task.reminderId = reminderId;
    this.store.tasks.push(task);
    return task;
  }
}

export default function taskServiceTest() {
  const nowMs = new Date(2026, 11, 17, 10, 0, 0).getTime();

  describe('TaskService', () => {
    it('createsTaskPersistsSchedulesAndSyncsWork', 0, async () => {
      const h = new TestHarness(nowMs);
      const rule = new TaskRule(TaskRepeat.ONCE, 9, 30, 1, 0);
      const message = await h.service.createTask('给王总发消息', rule);
      expect(message.indexOf('已创建委托任务') >= 0).assertTrue();
      expect(h.store.tasks.length).assertEqual(1);
      const task = h.store.tasks[0];
      expect(task.status).assertEqual(TaskStatus.SCHEDULED);
      expect(task.dueAt).assertEqual(new Date(2026, 11, 18, 9, 30, 0, 0).getTime());
      expect(task.reminderId).assertEqual(100);
      expect(h.scheduler.scheduleCalls).assertEqual(1);
      expect(h.scheduler.workEnabled).assertTrue();
      expect(h.sessionTitles.length).assertEqual(1);
      expect(h.sessionTitles[0].indexOf('委托 · ') === 0).assertTrue();
    });

    it('rejectsPastTaskWithoutPersisting', 0, async () => {
      const h = new TestHarness(nowMs);
      let failed = false;
      try {
        await h.service.createTask('过去任务', new TaskRule(TaskRepeat.ONCE, 9, 0, 0, 0));
      } catch (err) {
        failed = true;
      }
      expect(failed).assertTrue();
      expect(h.store.tasks.length).assertEqual(0);
      expect(h.sessionTitles.length).assertEqual(0);
    });

    it('completesDueSingleTaskAndDisablesWork', 0, async () => {
      const h = new TestHarness(nowMs);
      const task = h.addTask(new TaskRule(TaskRepeat.ONCE, 10, 0, 0, 0), nowMs, TaskStatus.SCHEDULED, 42);
      h.executor.defaultOutcome = new TaskRunOutcome(TaskRunOutcomeKind.COMPLETED, '已完成结果', '');
      await h.service.processDueTasks(false, 5);
      expect(h.executor.calls).assertEqual(1);
      expect(h.executor.lastPauseOnConfirmation).assertTrue();
      expect(h.executor.lastResume).assertFalse();
      expect(task.status).assertEqual(TaskStatus.DONE);
      expect(task.lastResult).assertEqual('已完成结果');
      expect(task.runCount).assertEqual(1);
      expect(h.scheduler.cancelledIds.indexOf(42) >= 0).assertTrue();
      expect(h.scheduler.workEnabled).assertFalse();
      expect(h.scheduler.notices.length).assertEqual(0);
    });

    it('reschedulesRepeatingTaskAfterSuccess', 0, async () => {
      const h = new TestHarness(nowMs);
      const task = h.addTask(new TaskRule(TaskRepeat.DAILY, 11, 0, -1, 0), nowMs, TaskStatus.SCHEDULED);
      h.executor.defaultOutcome = new TaskRunOutcome(TaskRunOutcomeKind.COMPLETED, '每日完成', '');
      await h.service.processDueTasks(false, 5);
      expect(task.status).assertEqual(TaskStatus.SCHEDULED);
      expect(task.dueAt).assertEqual(new Date(2026, 11, 17, 11, 0, 0, 0).getTime());
      expect(task.reminderId).assertEqual(100);
      expect(h.scheduler.scheduleCalls).assertEqual(1);
      expect(h.scheduler.workEnabled).assertTrue();
    });

    it('pausesToWaitingUserAndNotifies', 0, async () => {
      const h = new TestHarness(nowMs);
      const task = h.addTask(new TaskRule(TaskRepeat.ONCE, 10, 0, 0, 0), nowMs, TaskStatus.SCHEDULED);
      h.executor.outcomes.push(new TaskRunOutcome(TaskRunOutcomeKind.PAUSED));
      await h.service.processDueTasks(true, 2);
      expect(task.status).assertEqual(TaskStatus.WAITING_USER);
      expect(task.lastResult.indexOf('等待用户确认') >= 0).assertTrue();
      expect(h.scheduler.notices.indexOf('委托任务需要确认') >= 0).assertTrue();
      expect(h.scheduler.workEnabled).assertFalse();
    });

    it('resumesWaitingTaskWithForegroundConfirmation', 0, async () => {
      const h = new TestHarness(nowMs);
      const task = h.addTask(new TaskRule(TaskRepeat.ONCE, 10, 0, 0, 0), nowMs, TaskStatus.WAITING_USER);
      h.executor.defaultOutcome = new TaskRunOutcome(TaskRunOutcomeKind.COMPLETED, '恢复完成', '');
      await h.service.resumeTask(task.id, new DummyConfirmHandler());
      expect(h.executor.lastResume).assertTrue();
      expect(h.executor.lastPauseOnConfirmation).assertFalse();
      expect(h.executor.lastHandlerProvided).assertTrue();
      expect(task.status).assertEqual(TaskStatus.DONE);
      expect(task.lastResult).assertEqual('恢复完成');
      expect(task.runCount).assertEqual(1);
    });

    it('retriesFailedTaskAndRecordsFailure', 0, async () => {
      const h = new TestHarness(nowMs);
      const task = h.addTask(new TaskRule(TaskRepeat.ONCE, 10, 0, 0, 0), nowMs, TaskStatus.FAILED);
      h.executor.defaultOutcome = new TaskRunOutcome(TaskRunOutcomeKind.COMPLETED, '重试完成', '');
      await h.service.retryTask(task.id);
      expect(task.status).assertEqual(TaskStatus.DONE);
      expect(task.lastResult).assertEqual('重试完成');

      const failing = h.addTask(new TaskRule(TaskRepeat.ONCE, 10, 0, 0, 0), nowMs, TaskStatus.FAILED);
      h.executor.outcomes.push(new TaskRunOutcome(TaskRunOutcomeKind.FAILED, '', '模型不可用'));
      await h.service.retryTask(failing.id);
      expect(failing.status).assertEqual(TaskStatus.FAILED);
      expect(failing.lastError).assertEqual('模型不可用');
    });

    it('cancelsScheduledTaskAndCancelsReminder', 0, async () => {
      const h = new TestHarness(nowMs);
      const task = h.addTask(new TaskRule(TaskRepeat.ONCE, 10, 0, 0, 0), nowMs + 60000,
        TaskStatus.SCHEDULED, 55);
      await h.service.cancelTask(task.id);
      expect(task.status).assertEqual(TaskStatus.CANCELLED);
      expect(h.scheduler.cancelledIds.indexOf(55) >= 0).assertTrue();
      expect(h.scheduler.workEnabled).assertFalse();
    });

    it('deletesOnlyFinishedTaskAndItsSession', 0, async () => {
      const h = new TestHarness(nowMs);
      const task = h.addTask(new TaskRule(TaskRepeat.ONCE, 10, 0, 0, 0), nowMs, TaskStatus.DONE);
      await h.service.deleteTask(task.id);
      expect(h.store.tasks.length).assertEqual(0);
      expect(h.deletedSessions.indexOf('ses_existing') >= 0).assertTrue();

      const active = h.addTask(new TaskRule(TaskRepeat.ONCE, 10, 0, 0, 0), nowMs, TaskStatus.SCHEDULED);
      let failed = false;
      try {
        await h.service.deleteTask(active.id);
      } catch (err) {
        failed = true;
      }
      expect(failed).assertTrue();
    });

    it('createsWatchTaskWithoutSessionAndWithBackendWork', 0, async () => {
      const h = new TestHarness(nowMs);
      const spec = new WatchSpec('AI 行业新闻', ['https://example.com/feed.xml'], '');
      const message = await h.service.createWatchTask('AI 行业新闻', spec,
        new TaskRule(TaskRepeat.DAILY, 8, 0, -1, 0));
      expect(message.indexOf('已创建每日关注任务') >= 0).assertTrue();
      expect(h.store.tasks.length).assertEqual(1);
      const task = h.store.tasks[0];
      expect(task.kind).assertEqual(TaskKind.WATCH);
      expect(task.sessionId).assertEqual('');
      expect(task.reminderId).assertEqual(-1);
      expect(h.sessionTitles.length).assertEqual(0);
      expect(h.scheduler.workEnabled).assertTrue();
    });

    it('rejectsWatchTaskWithoutSourcesOrSearchConfig', 0, async () => {
      const h = new TestHarness(nowMs);
      let missingFailed = false;
      try {
        await h.service.createWatchTask('AI', new WatchSpec('AI', [], ''),
          new TaskRule(TaskRepeat.DAILY, 8, 0, -1, 0));
      } catch (err) {
        missingFailed = true;
      }
      expect(missingFailed).assertTrue();

      h.searchConfigured = false;
      let searchFailed = false;
      try {
        await h.service.createWatchTask('AI', new WatchSpec('AI', [], 'AI 新闻'),
          new TaskRule(TaskRepeat.DAILY, 8, 0, -1, 0));
      } catch (err) {
        searchFailed = true;
      }
      expect(searchFailed).assertTrue();
      expect(h.store.tasks.length).assertEqual(0);
    });

    it('watchUpdateReschedulesAndNotifiesOnlyWithNewContent', 0, async () => {
      const h = new TestHarness(nowMs);
      const task = h.addWatchTask(new TaskRule(TaskRepeat.DAILY, 8, 30, -1, 0), nowMs, TaskStatus.SCHEDULED);
      h.executor.defaultOutcome = new TaskRunOutcome(TaskRunOutcomeKind.COMPLETED, '今日 AI 摘要', '', 3);
      await h.service.processDueTasks(true, 2);
      expect(task.status).assertEqual(TaskStatus.SCHEDULED);
      expect(task.dueAt).assertEqual(new Date(2026, 11, 18, 8, 30, 0, 0).getTime());
      expect(task.lastResult).assertEqual('今日 AI 摘要');
      expect(task.failureCount).assertEqual(0);
      expect(h.scheduler.notices.indexOf('今日关注日报已生成') >= 0).assertTrue();
      expect(h.scheduler.workEnabled).assertTrue();
    });

    it('watchNoUpdateStaysSilent', 0, async () => {
      const h = new TestHarness(nowMs);
      const task = h.addWatchTask(new TaskRule(TaskRepeat.DAILY, 8, 30, -1, 0), nowMs, TaskStatus.SCHEDULED);
      h.executor.defaultOutcome = new TaskRunOutcome(TaskRunOutcomeKind.COMPLETED, '今日暂无新内容。', '', 0);
      await h.service.processDueTasks(true, 2);
      expect(task.status).assertEqual(TaskStatus.SCHEDULED);
      expect(task.lastResult).assertEqual('今日暂无新内容。');
      expect(h.scheduler.notices.length).assertEqual(0);
    });

    it('watchFailuresAutoRetryThenFailAfterThree', 0, async () => {
      const h = new TestHarness(nowMs);
      const task = h.addWatchTask(new TaskRule(TaskRepeat.DAILY, 8, 30, -1, 0), nowMs, TaskStatus.SCHEDULED);
      h.executor.defaultOutcome = new TaskRunOutcome(TaskRunOutcomeKind.FAILED, '', '网络超时');

      await h.service.processDueTasks(true, 2);
      expect(task.status).assertEqual(TaskStatus.SCHEDULED);
      expect(task.failureCount).assertEqual(1);
      expect(task.lastError).assertEqual('网络超时');
      expect(h.scheduler.notices.length).assertEqual(0);

      h.clock.now = task.dueAt;
      await h.service.processDueTasks(true, 2);
      expect(task.status).assertEqual(TaskStatus.SCHEDULED);
      expect(task.failureCount).assertEqual(2);
      expect(h.scheduler.notices.length).assertEqual(0);

      h.clock.now = task.dueAt;
      await h.service.processDueTasks(true, 2);
      expect(task.status).assertEqual(TaskStatus.FAILED);
      expect(task.failureCount).assertEqual(3);
      expect(h.scheduler.notices.indexOf('关注任务连续失败') >= 0).assertTrue();
      expect(h.scheduler.workEnabled).assertFalse();
    });

    it('processesDueTaskOnlyOnceUnderConcurrency', 0, async () => {
      const h = new TestHarness(nowMs);
      h.addTask(new TaskRule(TaskRepeat.ONCE, 10, 0, 0, 0), nowMs, TaskStatus.SCHEDULED);
      const first = h.service.processDueTasks(false, 1);
      const second = h.service.processDueTasks(false, 1);
      await first;
      await second;
      expect(h.executor.calls).assertEqual(1);
    });

    it('summarizesTaskListAndWatchResultHistory', 0, async () => {
      const watchStore = new SummaryWatchStore();
      const h = new TestHarness(nowMs, watchStore);
      expect((await h.service.listTasksSummary()).indexOf('没有') >= 0).assertTrue();

      const task = h.addTask(new TaskRule(TaskRepeat.ONCE, 10, 0, 0, 0), nowMs, TaskStatus.SCHEDULED, 9);
      task.lastResult = '委托完成结果';
      const watchTask = h.addWatchTask(new TaskRule(TaskRepeat.DAILY, 8, 0, -1, 0), nowMs,
        TaskStatus.SCHEDULED);
      watchTask.lastResult = '每日摘要';
      const list = await h.service.listTasksSummary();
      expect(list.indexOf(task.id) >= 0).assertTrue();
      expect(list.indexOf('关注') >= 0).assertTrue();
      expect(list.indexOf('委托完成结果') >= 0).assertTrue();

      const run = new TaskRun(watchTask.id);
      run.startedAt = nowMs;
      run.status = TaskRunStatus.UPDATED;
      run.newCount = 2;
      run.summary = '今日关注要点';
      run.sources = [new TaskRunSource('来源文章', 'https://example.com/a')];
      watchStore.runs.push(run);
      const failedRun = new TaskRun(watchTask.id);
      failedRun.startedAt = nowMs - 1000;
      failedRun.status = TaskRunStatus.FAILED;
      failedRun.error = '抓取超时';
      watchStore.runs.push(failedRun);
      const detail = await h.service.getTaskResultSummary(watchTask.id);
      expect(detail.indexOf('今日关注要点') >= 0).assertTrue();
      expect(detail.indexOf('https://example.com/a') >= 0).assertTrue();
      expect(detail.indexOf('抓取超时') >= 0).assertTrue();
      expect(detail.indexOf('每日摘要') >= 0).assertTrue();

      let missingFailed = false;
      try {
        await h.service.getTaskResultSummary('missing_task');
      } catch (err) {
        missingFailed = true;
      }
      expect(missingFailed).assertTrue();

      const doneTask = h.addTask(new TaskRule(TaskRepeat.ONCE, 10, 0, 0, 0), nowMs, TaskStatus.DONE);
      let runRejected = false;
      try {
        await h.service.runNow(doneTask.id);
      } catch (err) {
        runRejected = true;
      }
      expect(runRejected).assertTrue();
      const runningTask = h.addTask(new TaskRule(TaskRepeat.ONCE, 10, 0, 0, 0), nowMs,
        TaskStatus.RUNNING);
      let cancelRejected = false;
      try {
        await h.service.cancelTask(runningTask.id);
      } catch (err) {
        cancelRejected = true;
      }
      expect(cancelRejected).assertTrue();
    });
  });
}
