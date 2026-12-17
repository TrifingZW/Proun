import { describe, expect, it } from '@ohos/hypium';
import { parseToolArgumentsJson } from '../main/ets/domain/tools/ToolSchema';
import { FetchFeedTool, WebFetchTool, WebSearchTool } from '../main/ets/domain/tools/WebTools';
import { FeedGateway, SearchGateway } from '../main/ets/domain/watch/WatchPorts';
import { ParsedFeed, WatchItem } from '../main/ets/domain/watch/WatchModels';
import { TestToolContext } from './ToolTestDoubles';

class FakeSearchGateway implements SearchGateway {
  configured: boolean = true;
  items: WatchItem[] = [];
  shouldThrow: boolean = false;

  async isConfigured(): Promise<boolean> {
    return this.configured;
  }

  async search(query: string, limit: number): Promise<WatchItem[]> {
    if (this.shouldThrow) {
      throw new Error('search failed');
    }
    return this.items.slice(0, limit);
  }

  async testConnection(provider: string, apiKey: string): Promise<string> {
    return 'ok';
  }
}

class FakeFeedGateway implements FeedGateway {
  pageText: string = '网页正文内容';
  feed: ParsedFeed = new ParsedFeed('Proun Blog', []);
  shouldThrow: boolean = false;

  async fetchFeed(url: string): Promise<ParsedFeed> {
    if (this.shouldThrow) {
      throw new Error('feed failed');
    }
    return this.feed;
  }

  async fetchPageText(url: string, maxChars?: number): Promise<string> {
    if (this.shouldThrow) {
      throw new Error('fetch failed');
    }
    return this.pageText;
  }
}

export default function webToolsTest() {
  describe('WebTools', () => {
    it('searchesWithConfiguredProvider', 0, async () => {
      const search = new FakeSearchGateway();
      const item = new WatchItem('k1', 'AI 新闻', 'https://example.com/a', 'Tavily', 1700000000000,
        '这是摘要');
      search.items = [item];
      const context = new TestToolContext();
      context.search = search;
      const tool = new WebSearchTool();
      const result = await tool.execute(parseToolArgumentsJson('{"query":"AI","limit":3}'), context);
      expect(result.ok).assertTrue();
      expect(result.content.indexOf('AI 新闻') >= 0).assertTrue();
      expect(result.content.indexOf('https://example.com/a') >= 0).assertTrue();

      search.items = [];
      const none = await tool.execute(parseToolArgumentsJson('{"query":"AI"}'), context);
      expect(none.ok).assertTrue();
      expect(none.content.indexOf('没有找到') >= 0).assertTrue();

      search.configured = false;
      expect((await tool.execute(parseToolArgumentsJson('{"query":"AI"}'), context)).ok).assertFalse();
      search.configured = true;
      expect((await tool.execute(parseToolArgumentsJson('{"query":"AI","limit":99}'), context)).ok)
        .assertFalse();
      expect((await tool.execute(parseToolArgumentsJson('{"query":""}'), context)).ok).assertFalse();
      search.shouldThrow = true;
      expect((await tool.execute(parseToolArgumentsJson('{"query":"AI"}'), context)).ok).assertFalse();
      const missing = await tool.execute(parseToolArgumentsJson('{"query":"AI"}'), new TestToolContext());
      expect(missing.ok).assertFalse();
    });

    it('fetchesPageTextAndFeeds', 0, async () => {
      const feedGateway = new FakeFeedGateway();
      feedGateway.feed = new ParsedFeed('Proun Blog', [
        new WatchItem('k2', '最新文章', 'https://example.com/post', 'Proun Blog', 1700000000000, '文章摘要')
      ]);
      const context = new TestToolContext();
      context.feeds = feedGateway;
      const fetch = new WebFetchTool();
      const page = await fetch.execute(parseToolArgumentsJson('{"url":"https://example.com"}'), context);
      expect(page.ok).assertTrue();
      expect(page.content.indexOf('网页正文内容') >= 0).assertTrue();
      expect((await fetch.execute(parseToolArgumentsJson('{"url":"ftp://x"}'), context)).ok).assertFalse();

      const feedTool = new FetchFeedTool();
      const feed = await feedTool.execute(parseToolArgumentsJson('{"url":"https://example.com/feed"}'),
        context);
      expect(feed.ok).assertTrue();
      expect(feed.content.indexOf('最新文章') >= 0).assertTrue();
      feedGateway.feed = new ParsedFeed('空订阅源', []);
      const emptyFeed = await feedTool.execute(
        parseToolArgumentsJson('{"url":"https://example.com/feed"}'), context
      );
      expect(emptyFeed.ok).assertTrue();
      expect(emptyFeed.content.indexOf('没有条目') >= 0).assertTrue();
      feedGateway.shouldThrow = true;
      expect((await feedTool.execute(parseToolArgumentsJson('{"url":"https://example.com/feed"}'),
        context)).ok).assertFalse();
      expect((await feedTool.execute(parseToolArgumentsJson('{"url":"not-a-url"}'), context)).ok)
        .assertFalse();
      expect((await fetch.execute(parseToolArgumentsJson('{"url":"https://example.com"}'), context)).ok)
        .assertFalse();

      const missing = await fetch.execute(parseToolArgumentsJson('{"url":"https://example.com"}'),
        new TestToolContext());
      expect(missing.ok).assertFalse();
    });
  });
}
