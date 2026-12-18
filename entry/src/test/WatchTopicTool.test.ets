import { describe, expect, it } from '@ohos/hypium';
import { WatchTopicTool } from '../main/ets/domain/tools/WatchTopicTool';
import { ReminderGateway, TelephonyGateway, ToolRunContext } from '../main/ets/domain/tools/AgentTool';
import { TaskGateway } from '../main/ets/domain/tasks/TaskGateway';
import { TaskRule } from '../main/ets/domain/tasks/Task';
import { WatchSpec } from '../main/ets/domain/watch/WatchModels';
import { parseToolArgumentsJson } from '../main/ets/domain/tools/ToolSchema';

class RecordingWatchGateway implements TaskGateway {
  createCalls: number = 0;
  watchCalls: number = 0;
  topic: string = '';
  spec: WatchSpec | null = null;
  rule: TaskRule | null = null;
  shouldThrow: boolean = false;

  async createTask(goal: string, rule: TaskRule): Promise<string> {
    return 'delegate';
  }

  async createWatchTask(topic: string, spec: WatchSpec, rule: TaskRule): Promise<string> {
    this.watchCalls++;
    if (this.shouldThrow) {
      throw new Error('store unavailable');
    }
    this.topic = topic;
    this.spec = spec;
    this.rule = rule;
    return '已创建每日关注任务。';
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

class DummyReminderGateway2 implements ReminderGateway {
  async scheduleAlarm(hour: number, minute: number, dayOffset: number, repeatDaily: boolean,
    label: string): Promise<string> {
    return 'ok';
  }
}

class DummyTelephonyGateway2 implements TelephonyGateway {
  async openCall(number: string): Promise<string> {
    return 'ok';
  }

  async openSmsComposer(number: string, message: string): Promise<string> {
    return 'ok';
  }
}

class WatchContext implements ToolRunContext {
  readonly reminders: ReminderGateway = new DummyReminderGateway2();
  readonly telephony: TelephonyGateway = new DummyTelephonyGateway2();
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

export default function watchTopicToolTest() {
  const fixedNow = new Date(2026, 11, 17, 10, 0, 0).getTime();

  describe('WatchTopicTool', () => {
    it('createsDailyWatchWithFeeds', 0, async () => {
      const gateway = new RecordingWatchGateway();
      const tool = new WatchTopicTool();
      const args = parseToolArgumentsJson(
        '{"topic":"AI 行业新闻","feeds":["https://example.com/feed.xml"],"hour":8,"minute":0}'
      );
      const result = await tool.execute(args, new WatchContext(gateway, fixedNow));
      expect(result.ok).assertTrue();
      expect(gateway.watchCalls).assertEqual(1);
      expect(gateway.topic).assertEqual('AI 行业新闻');
      expect(gateway.spec !== null ? gateway.spec.feeds.length : 0).assertEqual(1);
      expect(gateway.rule !== null ? gateway.rule.repeat : '').assertEqual('daily');
      expect(tool.requiresConfirmation).assertFalse();
      expect(tool.name).assertEqual('watch_topic');
    });

    it('supportsSearchQuerySource', 0, async () => {
      const gateway = new RecordingWatchGateway();
      const tool = new WatchTopicTool();
      const result = await tool.execute(
        parseToolArgumentsJson('{"topic":"机器人","searchQuery":"机器人 新闻","hour":9,"minute":30}'),
        new WatchContext(gateway, fixedNow)
      );
      expect(result.ok).assertTrue();
      expect(gateway.spec !== null ? gateway.spec.searchQuery : '').assertEqual('机器人 新闻');
    });

    it('rejectsMissingSourceInvalidFeedAndTooManyFeeds', 0, async () => {
      const gateway = new RecordingWatchGateway();
      const tool = new WatchTopicTool();
      const noSource = await tool.execute(
        parseToolArgumentsJson('{"topic":"AI","hour":8,"minute":0}'),
        new WatchContext(gateway, fixedNow)
      );
      expect(noSource.ok).assertFalse();

      const badFeed = await tool.execute(
        parseToolArgumentsJson('{"topic":"AI","feeds":["ftp://x"],"hour":8,"minute":0}'),
        new WatchContext(gateway, fixedNow)
      );
      expect(badFeed.ok).assertFalse();

      const tooMany = await tool.execute(
        parseToolArgumentsJson(
          '{"topic":"AI","feeds":["https://a.com/1","https://a.com/2","https://a.com/3",' +
            '"https://a.com/4","https://a.com/5","https://a.com/6"],"hour":8,"minute":0}'
        ),
        new WatchContext(gateway, fixedNow)
      );
      expect(tooMany.ok).assertFalse();
      expect(gateway.watchCalls).assertEqual(0);
    });

    it('mapsGatewayFailureToFailedResult', 0, async () => {
      const gateway = new RecordingWatchGateway();
      gateway.shouldThrow = true;
      const tool = new WatchTopicTool();
      const result = await tool.execute(
        parseToolArgumentsJson(
          '{"topic":"AI","feeds":["https://example.com/feed.xml"],"hour":8,"minute":0}'
        ),
        new WatchContext(gateway, fixedNow)
      );
      expect(result.ok).assertFalse();
      expect(result.content.indexOf('创建关注任务失败') >= 0).assertTrue();
    });
  });
}
