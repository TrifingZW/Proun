import { ReminderGateway, TelephonyGateway, ToolRunContext } from '../main/ets/domain/tools/AgentTool';
import { DeviceGateway } from '../main/ets/domain/tools/DeviceGateway';
import { NoteGateway } from '../main/ets/domain/tools/NoteGateway';
import { PermissionGateway } from '../main/ets/domain/tools/PermissionGateway';
import { TaskGateway } from '../main/ets/domain/tasks/TaskGateway';
import { TaskRule } from '../main/ets/domain/tasks/Task';
import { FeedGateway, SearchGateway } from '../main/ets/domain/watch/WatchPorts';
import { WatchSpec } from '../main/ets/domain/watch/WatchModels';

export class NoopReminderGateway implements ReminderGateway {
  async scheduleAlarm(hour: number, minute: number, dayOffset: number, repeatDaily: boolean,
    label: string): Promise<string> {
    return '已创建提醒';
  }
}

export class NoopTelephonyGateway implements TelephonyGateway {
  async openCall(number: string): Promise<string> {
    return '已打开通话界面';
  }

  async openSmsComposer(number: string, message: string): Promise<string> {
    return '已打开短信界面';
  }
}

export class RecordingTaskGateway implements TaskGateway {
  createdGoal: string = '';
  createdRule: TaskRule | null = null;
  watchTopic: string = '';
  listedCalls: number = 0;
  resultCalls: number = 0;
  lastTaskId: string = '';
  cancelled: string[] = [];
  runNowIds: string[] = [];
  retried: string[] = [];
  deleted: string[] = [];
  throwOnOperation: boolean = false;

  private maybeThrow(): void {
    if (this.throwOnOperation) {
      throw new Error('task gateway failed');
    }
  }

  async createTask(goal: string, rule: TaskRule): Promise<string> {
    this.maybeThrow();
    this.createdGoal = goal;
    this.createdRule = rule;
    return '已创建委托任务。';
  }

  async createWatchTask(topic: string, spec: WatchSpec, rule: TaskRule): Promise<string> {
    this.maybeThrow();
    this.watchTopic = topic;
    return '已创建每日关注任务。';
  }

  async listTasksSummary(): Promise<string> {
    this.maybeThrow();
    this.listedCalls++;
    return '任务列表（共 0 个）';
  }

  async getTaskResultSummary(taskId: string): Promise<string> {
    this.maybeThrow();
    this.resultCalls++;
    this.lastTaskId = taskId;
    return `任务结果：${taskId}`;
  }

  async cancelTask(taskId: string): Promise<void> {
    this.maybeThrow();
    this.cancelled.push(taskId);
  }

  async runNow(taskId: string): Promise<void> {
    this.maybeThrow();
    this.runNowIds.push(taskId);
  }

  async retryTask(taskId: string): Promise<void> {
    this.maybeThrow();
    this.retried.push(taskId);
  }

  async deleteTask(taskId: string): Promise<void> {
    this.maybeThrow();
    this.deleted.push(taskId);
  }
}

export class TestToolContext implements ToolRunContext {
  readonly reminders: ReminderGateway = new NoopReminderGateway();
  readonly telephony: TelephonyGateway = new NoopTelephonyGateway();
  readonly tasks: TaskGateway;
  permissions?: PermissionGateway;
  notes?: NoteGateway;
  device?: DeviceGateway;
  search?: SearchGateway;
  feeds?: FeedGateway;
  nowValue: number;

  constructor(nowValue: number = 0, tasks: TaskGateway = new RecordingTaskGateway()) {
    this.nowValue = nowValue;
    this.tasks = tasks;
  }

  now(): number {
    return this.nowValue;
  }
}
