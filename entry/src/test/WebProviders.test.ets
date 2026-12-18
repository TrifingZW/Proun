import { describe, expect, it } from '@ohos/hypium';
import {
  BILIBILI_POPULAR_API,
  bilibiliHotApiUrl,
  formatBilibiliHotText,
  isBilibiliHotQuery,
  parseBilibiliPopularItems
} from '../main/ets/infra/web/BilibiliHotParser';
import {
  buildBingSearchUrl,
  buildGoogleNewsSearchUrl,
  isAiNewsQuery,
  normalizeSearchLimit,
  parseSearchFeed
} from '../main/ets/infra/web/SearchFeedSupport';

export default function webProvidersTest() {
  describe('WebProviders', () => {
    it('mapsBilibiliHotUrlsAndFormatsVideos', 0, () => {
      expect(bilibiliHotApiUrl('https://www.bilibili.com/v/popular/rank/all')).assertEqual(BILIBILI_POPULAR_API);
      expect(bilibiliHotApiUrl('https://www.bilibili.com/')).assertEqual(BILIBILI_POPULAR_API);
      const apiUrl = 'https://api.bilibili.com/x/web-interface/popular?ps=5&pn=2';
      expect(bilibiliHotApiUrl(apiUrl)).assertEqual(apiUrl);
      expect(bilibiliHotApiUrl('https://example.com/hot')).assertEqual(null);
      expect(isBilibiliHotQuery('获取哔哩哔哩热点信息')).assertTrue();
      expect(isBilibiliHotQuery('获取 AI 行业新闻')).assertFalse();

      const payload = '{"code":0,"data":{"list":[' +
        '{"title":"热门视频一","bvid":"BV1test","owner":{"name":"UP一"},' +
        '"stat":{"view":12345},"pubdate":1700000000},' +
        '{"title":"热门视频二","aid":99,"owner":{"name":"UP二"},"stat":{"view":678}}' +
        ']}}';
      const items = parseBilibiliPopularItems(payload, 10);
      expect(items.length).assertEqual(2);
      expect(items[0].title).assertEqual('热门视频一');
      expect(items[0].url).assertEqual('https://www.bilibili.com/video/BV1test');
      expect(items[0].source).assertEqual('哔哩哔哩');
      expect(items[0].snippet.indexOf('UP一') >= 0).assertTrue();
      expect(items[0].snippet.indexOf('12345') >= 0).assertTrue();
      expect(items[0].publishedAt).assertEqual(1700000000000);
      expect(items[1].url).assertEqual('https://www.bilibili.com/video/av99');

      const text = formatBilibiliHotText(payload, 4000);
      expect(text.indexOf('热门视频一') >= 0).assertTrue();
      expect(text.indexOf('https://www.bilibili.com/video/BV1test') >= 0).assertTrue();
      expect(formatBilibiliHotText(payload, 60).indexOf('列表已截断') >= 0).assertTrue();

      let failed = false;
      try {
        parseBilibiliPopularItems('{"code":-412,"message":"请求被拦截"}', 5);
      } catch (err) {
        failed = true;
      }
      expect(failed).assertTrue();
    });

    it('buildsFallbackSearchUrlsAndParsesRss', 0, () => {
      const googleUrl = buildGoogleNewsSearchUrl('AI 行业新闻', 5);
      expect(googleUrl.indexOf('https://news.google.com/rss/search?q=') === 0).assertTrue();
      expect(googleUrl.indexOf('ceid=CN:zh-Hans') >= 0).assertTrue();
      const bingUrl = buildBingSearchUrl('AI 行业新闻', 5);
      expect(bingUrl.indexOf('https://cn.bing.com/search?q=') === 0).assertTrue();
      expect(bingUrl.indexOf('format=rss') >= 0).assertTrue();
      expect(normalizeSearchLimit(0)).assertEqual(1);
      expect(normalizeSearchLimit(99)).assertEqual(20);
      expect(isAiNewsQuery('获取 AI 行业新闻')).assertTrue();
      expect(isAiNewsQuery('人工智能最新动态')).assertTrue();
      expect(isAiNewsQuery('daily news')).assertFalse();

      const rss = '<?xml version="1.0" encoding="utf-8"?>' +
        '<rss version="2.0"><channel><title>AI 新闻</title>' +
        '<item><title>大模型发布</title><link>https://example.com/a</link>' +
        '<description>新模型发布摘要</description>' +
        '<pubDate>Mon, 01 Jan 2024 00:00:00 GMT</pubDate></item>' +
        '<item><title>第二篇</title><link>https://example.com/b</link>' +
        '<description>摘要二</description></item>' +
        '</channel></rss>';
      const items = parseSearchFeed(rss, 'https://example.com/feed', 'Google News', 1);
      expect(items.length).assertEqual(1);
      expect(items[0].title).assertEqual('大模型发布');
      expect(items[0].url).assertEqual('https://example.com/a');
      expect(items[0].source).assertEqual('Google News');
      expect(items[0].snippet.indexOf('新模型发布摘要') >= 0).assertTrue();
      expect(items[0].publishedAt > 0).assertTrue();
    });
  });
}
