import { describe, expect, it } from '@ohos/hypium';
import { DelegateTaskTool } from '../main/ets/domain/tools/DelegateTaskTool';
import { ReminderGateway, TelephonyGateway, ToolRunContext } from '../main/ets/domain/tools/AgentTool';
import { TaskGateway } from '../main/ets/domain/tasks/TaskGateway';
import { TaskRule } from '../main/ets/domain/tasks/Task';
import { WatchSpec } from '../main/ets/domain/watch/WatchModels';
import { parseToolArgumentsJson } from '../main/ets/domain/tools/ToolSchema';

class RecordingTaskGateway implements TaskGateway {
  calls: number = 0;
  lastGoal: string = '';
  lastRule: TaskRule | null = null;
  shouldThrow: boolean = false;

  async createTask(goal: string, rule: TaskRule): Promise<string> {
    this.calls++;
    if (this.shouldThrow) {
      throw new Error('store unavailable');
    }
    this.lastGoal = goal;
    this.lastRule = rule;
    return '已创建委托任务，明天 09:00 触发。';
  }

  async createWatchTask(topic: string, spec: WatchSpec, rule: TaskRule): Promise<string> {
    this.calls++;
    return 'watch-created';
  }

  async listTasksSummary(): Promise<string> {
    return 'no tasks';
  }

  async getTaskResultSummary(taskId: string): Promise<string> {
    return 'task-result';
  }

  async cancelTask(taskId: string): Promise<void> {
  }

  async runNow(taskId: string): Promise<void> {
  }

  async retryTask(taskId: string): Promise<void> {
  }

  async deleteTask(taskId: string): Promise<void> {
  }
}

class DummyReminderGateway implements ReminderGateway {
  async scheduleAlarm(hour: number, minute: number, dayOffset: number, repeatDaily: boolean,
    label: string): Promise<string> {
    return 'ok';
  }
}

class DummyTelephonyGateway implements TelephonyGateway {
  async openCall(number: string): Promise<string> {
    return 'ok';
  }

  async openSmsComposer(number: string, message: string): Promise<string> {
    return 'ok';
  }
}

class DelegateContext implements ToolRunContext {
  readonly reminders: ReminderGateway = new DummyReminderGateway();
  readonly telephony: TelephonyGateway = new DummyTelephonyGateway();
  readonly tasks: TaskGateway;
  nowValue: number;

  constructor(gateway: TaskGateway, nowValue: number) {
    this.tasks = gateway;
    this.nowValue = nowValue;
  }

  now(): number {
    return this.nowValue;
  }
}

export default function delegateTaskToolTest() {
  const fixedNow = new Date(2026, 11, 17, 10, 0, 0).getTime();

  describe('DelegateTaskTool', () => {
    it('createsTaskWithValidArguments', 0, async () => {
      const gateway = new RecordingTaskGateway();
      const tool = new DelegateTaskTool();
      const args = parseToolArgumentsJson(
        '{"goal":"给王总发消息确认会议时间","repeat":"once","dayOffset":1,"hour":9,"minute":0}'
      );
      const result = await tool.execute(args, new DelegateContext(gateway, fixedNow));
      expect(result.ok).assertTrue();
      expect(result.content.indexOf('已创建') >= 0).assertTrue();
      expect(gateway.calls).assertEqual(1);
      expect(gateway.lastGoal).assertEqual('给王总发消息确认会议时间');
      expect(gateway.lastRule !== null ? gateway.lastRule.repeat : '').assertEqual('once');
      expect(gateway.lastRule !== null ? gateway.lastRule.dayOffset : -99).assertEqual(1);
      expect(tool.requiresConfirmation).assertFalse();
      expect(tool.name).assertEqual('delegate_task');
    });

    it('rejectsWeeklyWithoutWeekday', 0, async () => {
      const gateway = new RecordingTaskGateway();
      const tool = new DelegateTaskTool();
      const args = parseToolArgumentsJson('{"goal":"周报","repeat":"weekly","hour":17,"minute":0}');
      const result = await tool.execute(args, new DelegateContext(gateway, fixedNow));
      expect(result.ok).assertFalse();
      expect(gateway.calls).assertEqual(0);
    });

    it('rejectsPastTimeAndMissingGoal', 0, async () => {
      const gateway = new RecordingTaskGateway();
      const tool = new DelegateTaskTool();
      const pastArgs = parseToolArgumentsJson(
        '{"goal":"提醒","repeat":"once","dayOffset":0,"hour":9,"minute":0}'
      );
      const pastResult = await tool.execute(pastArgs, new DelegateContext(gateway, fixedNow));
      expect(pastResult.ok).assertFalse();
      const emptyGoal = await tool.execute(
        parseToolArgumentsJson('{"goal":"  ","repeat":"daily","hour":9,"minute":0}'),
        new DelegateContext(gateway, fixedNow)
      );
      expect(emptyGoal.ok).assertFalse();
      expect(gateway.calls).assertEqual(0);
    });

    it('mapsGatewayFailureToFailedResult', 0, async () => {
      const gateway = new RecordingTaskGateway();
      gateway.shouldThrow = true;
      const tool = new DelegateTaskTool();
      const result = await tool.execute(
        parseToolArgumentsJson('{"goal":"整理报告","repeat":"daily","hour":9,"minute":0}'),
        new DelegateContext(gateway, fixedNow)
      );
      expect(result.ok).assertFalse();
      expect(result.content.indexOf('创建委托任务失败') >= 0).assertTrue();
    });
  });
}
