import { describe, expect, it } from '@ohos/hypium';
import { CancelToken } from '../main/ets/common/CancelToken';
import { ModelConfig } from '../main/ets/domain/models/ModelConfig';
import { WATCH_SUMMARY_SYSTEM_PROMPT } from '../main/ets/domain/prompts/WatchPrompts';
import { ModelRuntime, ModelRuntimeProvider } from '../main/ets/domain/tasks/ModelRuntime';
import { Task, TaskKind, TaskRepeat, TaskRule } from '../main/ets/domain/tasks/Task';
import { TaskRun, TaskRunStatus } from '../main/ets/domain/tasks/TaskRun';
import { TaskRunOutcomeKind } from '../main/ets/domain/tasks/TaskPorts';
import { ParsedFeed, WatchItem, WatchSpec } from '../main/ets/domain/watch/WatchModels';
import { FeedGateway, SearchGateway, WatchStore } from '../main/ets/domain/watch/WatchPorts';
import { LlmClient, LlmRequest, LlmResponse, LlmStreamListener } from '../main/ets/infra/llm/LlmClient';
import { WatchExecutor } from '../main/ets/service/WatchExecutor';

class FakeFeedGateway implements FeedGateway {
  feeds: Map<string, ParsedFeed> = new Map<string, ParsedFeed>();
  pages: Map<string, string> = new Map<string, string>();
  failingFeeds: Set<string> = new Set<string>();
  feedCalls: number = 0;
  pageCalls: number = 0;

  async fetchFeed(url: string): Promise<ParsedFeed> {
    this.feedCalls++;
    if (this.failingFeeds.has(url)) {
      throw new Error('feed unavailable');
    }
    const feed = this.feeds.get(url);
    return feed === undefined ? new ParsedFeed('empty', []) : feed;
  }

  async fetchPageText(url: string): Promise<string> {
    this.pageCalls++;
    const text = this.pages.get(url);
    if (text === undefined) {
      throw new Error('page unavailable');
    }
    return text;
  }
}

class FakeSearchGateway implements SearchGateway {
  configured: boolean = true;
  items: WatchItem[] = [];
  calls: number = 0;

  async isConfigured(): Promise<boolean> {
    return this.configured;
  }

  async search(query: string, limit: number): Promise<WatchItem[]> {
    this.calls++;
    return this.items.slice();
  }

  async testConnection(provider: string, apiKey: string): Promise<string> {
    return 'ok';
  }
}

class FakeWatchStore implements WatchStore {
  cursor: number = -1;
  seenKeys: string[] = [];
  runs: TaskRun[] = [];
  pruned: number = 0;

  async getCursor(taskId: string): Promise<number> {
    return this.cursor;
  }

  async setCursor(taskId: string, cursorAt: number, updatedAt: number): Promise<void> {
    this.cursor = cursorAt;
  }

  async listSeenKeys(taskId: string): Promise<string[]> {
    return this.seenKeys.slice();
  }

  async markSeen(taskId: string, items: WatchItem[], seenAt: number): Promise<void> {
    for (let i = 0; i < items.length; i++) {
      this.seenKeys.push(items[i].key);
    }
  }

  async insertRun(run: TaskRun): Promise<void> {
    this.runs.push(run);
  }

  async listRuns(taskId: string, limit: number): Promise<TaskRun[]> {
    return this.runs.slice(0, limit);
  }

  async prune(taskId: string, seenBefore: number, keepRuns: number): Promise<void> {
    this.pruned++;
  }
}

class FakeModelProvider implements ModelRuntimeProvider {
  calls: number = 0;

  async resolve(): Promise<ModelRuntime> {
    this.calls++;
    return new ModelRuntime(
      new ModelConfig('cfg_1', 'test', 'https://example.com/v1', 'test-model'),
      'sk-test'
    );
  }
}

class FakeWatchLlm implements LlmClient {
  requests: LlmRequest[] = [];
  fail: boolean = false;
  reply: string = '今日摘要：要点一。';

  async generate(request: LlmRequest, listener: LlmStreamListener,
    cancelToken: CancelToken): Promise<LlmResponse> {
    this.requests.push(request);
    if (this.fail) {
      throw new Error('llm down');
    }
    const response = new LlmResponse();
    response.content = this.reply;
    return response;
  }

  async testConnection(config: ModelConfig, apiKey: string): Promise<string> {
    return 'ok';
  }
}

class WatchHarness {
  clockNow: number;
  feedGateway: FakeFeedGateway = new FakeFeedGateway();
  searchGateway: FakeSearchGateway = new FakeSearchGateway();
  store: FakeWatchStore = new FakeWatchStore();
  modelProvider: FakeModelProvider = new FakeModelProvider();
  llm: FakeWatchLlm = new FakeWatchLlm();
  executor: WatchExecutor;
  private counter: number = 0;

  constructor(now: number) {
    this.clockNow = now;
    this.executor = new WatchExecutor(this.llm, this.modelProvider, this.feedGateway, this.searchGateway,
      this.store, () => this.clockNow);
  }

  nextTask(spec: WatchSpec): Task {
    this.counter++;
    const task = new Task('AI 新闻', new TaskRule(TaskRepeat.DAILY, 8, 0, -1, 0), this.clockNow + 3600000,
      '');
    task.id = `task_test_${this.counter}`;
    task.kind = TaskKind.WATCH;
    task.watchSpecJson = spec.toJson();
    return task;
  }
}

function item(key: string, title: string, url: string, publishedAt: number, snippet: string): WatchItem {
  return new WatchItem(key, title, url, '测试源', publishedAt, snippet);
}

export default function watchExecutorTest() {
  const now = new Date(2026, 11, 17, 10, 0, 0).getTime();

  describe('WatchExecutor', () => {
    it('recordsNoUpdateWithoutCallingModelWhenNoNewItems', 0, async () => {
      const h = new WatchHarness(now);
      const spec = new WatchSpec('AI 新闻', ['https://example.com/feed.xml'], '');
      h.feedGateway.feeds.set('https://example.com/feed.xml', new ParsedFeed('测试源', []));
      const task = h.nextTask(spec);
      const outcome = await h.executor.execute(task, false, true, null, new CancelToken());
      expect(outcome.kind).assertEqual(TaskRunOutcomeKind.COMPLETED);
      expect(outcome.newCount).assertEqual(0);
      expect(outcome.finalAnswer).assertEqual('今日暂无新内容。');
      expect(h.llm.requests.length).assertEqual(0);
      expect(h.store.runs.length).assertEqual(1);
      expect(h.store.runs[0].status).assertEqual(TaskRunStatus.NO_UPDATE);
      expect(h.store.cursor).assertEqual(now);
      expect(h.store.seenKeys.length).assertEqual(0);
    });

    it('summarizesOnlyUnseenFreshItemsAndMarksSeen', 0, async () => {
      const h = new WatchHarness(now);
      const spec = new WatchSpec('AI 新闻', ['https://example.com/feed.xml'], '');
      const fresh = item('key_fresh', '新条目标题', 'https://example.com/1', now - 3600000, '新条目摘要');
      const seen = item('key_seen', '已见标题', 'https://example.com/2', now - 1800000, '已见摘要');
      const old = item('key_old', '过期标题', 'https://example.com/3', now - 25 * 3600000, '过期摘要');
      h.feedGateway.feeds.set('https://example.com/feed.xml', new ParsedFeed('测试源', [fresh, seen, old]));
      h.store.seenKeys.push('key_seen');
      const task = h.nextTask(spec);
      const outcome = await h.executor.execute(task, false, true, null, new CancelToken());

      expect(outcome.kind).assertEqual(TaskRunOutcomeKind.COMPLETED);
      expect(outcome.newCount).assertEqual(1);
      expect(outcome.finalAnswer).assertEqual('今日摘要：要点一。');
      expect(h.llm.requests.length).assertEqual(1);
      const request = h.llm.requests[0];
      expect(request.systemPrompt).assertEqual(WATCH_SUMMARY_SYSTEM_PROMPT);
      expect(request.tools.length).assertEqual(0);
      const userContent = request.messages[0].content;
      expect(userContent.indexOf('新条目标题') >= 0).assertTrue();
      expect(userContent.indexOf('已见标题') < 0).assertTrue();
      expect(userContent.indexOf('过期标题') < 0).assertTrue();
      expect(h.store.runs[0].status).assertEqual(TaskRunStatus.UPDATED);
      expect(h.store.runs[0].newCount).assertEqual(1);
      expect(h.store.runs[0].sources.length).assertEqual(1);
      expect(h.store.seenKeys.indexOf('key_fresh') >= 0).assertTrue();
      expect(h.store.cursor).assertEqual(now);
    });

    it('usesFirstRunLookbackAndEnrichesShortSnippets', 0, async () => {
      const h = new WatchHarness(now);
      const spec = new WatchSpec('科技', ['https://example.com/feed.xml'], '');
      const noSnippet = item('key_short', '短摘要条目', 'https://example.com/4', now - 2 * 3600000, '');
      const tooOld = item('key_too_old', '太久条目', 'https://example.com/5', now - 25 * 3600000, '旧');
      h.feedGateway.feeds.set('https://example.com/feed.xml', new ParsedFeed('测试源', [noSnippet, tooOld]));
      h.feedGateway.pages.set('https://example.com/4',
        '这是通过网页正文抓取补充的一段较长内容，用于测试关注任务在摘要不足时会补充正文。');
      const task = h.nextTask(spec);
      const outcome = await h.executor.execute(task, false, true, null, new CancelToken());
      expect(outcome.newCount).assertEqual(1);
      expect(h.feedGateway.pageCalls).assertEqual(1);
      expect(h.llm.requests[0].messages[0].content.indexOf('网页正文抓取补充') >= 0).assertTrue();
      expect(h.llm.requests[0].messages[0].content.indexOf('太久条目') < 0).assertTrue();
    });

    it('mergesAndDeduplicatesFeedAndSearchSources', 0, async () => {
      const h = new WatchHarness(now);
      const shared = item('same_key', '共享标题', 'https://example.com/shared', now - 3600000, '共享摘要');
      const searchOnly = item('search_key', '搜索独有', 'https://example.com/search', now - 1800000,
        '搜索摘要');
      h.feedGateway.feeds.set('https://example.com/feed.xml', new ParsedFeed('测试源', [shared]));
      h.searchGateway.items = [shared, searchOnly];
      const spec = new WatchSpec('AI 新闻', ['https://example.com/feed.xml'], 'AI 新闻');
      const task = h.nextTask(spec);
      const outcome = await h.executor.execute(task, false, true, null, new CancelToken());
      expect(outcome.newCount).assertEqual(2);
      expect(h.searchGateway.calls).assertEqual(1);
      const content = h.llm.requests[0].messages[0].content;
      expect(content.indexOf('共享标题') >= 0).assertTrue();
      expect(content.indexOf('搜索独有') >= 0).assertTrue();
    });

    it('keepsSeenAndCursorUnchangedWhenModelFails', 0, async () => {
      const h = new WatchHarness(now);
      const spec = new WatchSpec('AI 新闻', ['https://example.com/feed.xml'], '');
      h.feedGateway.feeds.set('https://example.com/feed.xml', new ParsedFeed('测试源', [
        item('key_new', '新条目', 'https://example.com/new', now - 3600000, '摘要内容')
      ]));
      h.llm.fail = true;
      const task = h.nextTask(spec);
      const outcome = await h.executor.execute(task, false, true, null, new CancelToken());
      expect(outcome.kind).assertEqual(TaskRunOutcomeKind.FAILED);
      expect(outcome.error).assertEqual('llm down');
      expect(h.store.seenKeys.length).assertEqual(0);
      expect(h.store.cursor).assertEqual(-1);
      expect(h.store.runs.length).assertEqual(1);
      expect(h.store.runs[0].status).assertEqual(TaskRunStatus.FAILED);
      expect(h.store.runs[0].error).assertEqual('llm down');
    });

    it('failsWhenAllSourcesFail', 0, async () => {
      const h = new WatchHarness(now);
      h.feedGateway.failingFeeds.add('https://example.com/feed.xml');
      h.searchGateway.configured = false;
      const spec = new WatchSpec('AI 新闻', ['https://example.com/feed.xml'], 'AI 新闻');
      const task = h.nextTask(spec);
      const outcome = await h.executor.execute(task, false, true, null, new CancelToken());
      expect(outcome.kind).assertEqual(TaskRunOutcomeKind.FAILED);
      expect(outcome.error.indexOf('抓取来源全部失败') >= 0).assertTrue();
      expect(h.store.runs[0].status).assertEqual(TaskRunStatus.FAILED);
    });
  });
}
