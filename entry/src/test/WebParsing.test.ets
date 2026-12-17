import { describe, expect, it } from '@ohos/hypium';
import { isHttpUrl, itemKeyFor, normalizeUrl } from '../main/ets/common/WebUrl';
import { parseFeed } from '../main/ets/infra/web/FeedParser';
import { decodeHtmlEntities, htmlToText } from '../main/ets/infra/web/HtmlTextExtractor';

export default function webParsingTest() {
  describe('WebUrl', () => {
    it('validatesPublicHttpUrls', 0, () => {
      expect(isHttpUrl('https://example.com/feed.xml')).assertTrue();
      expect(isHttpUrl('HTTPS://Example.com/feed.xml')).assertTrue();
      expect(isHttpUrl('http://sub.example.com:8080/news')).assertTrue();
      expect(isHttpUrl('http://localhost/feed')).assertFalse();
      expect(isHttpUrl('http://127.0.0.1/feed')).assertFalse();
      expect(isHttpUrl('http://192.168.1.10/feed')).assertFalse();
      expect(isHttpUrl('http://10.0.0.1/feed')).assertFalse();
      expect(isHttpUrl('http://172.16.0.1/feed')).assertFalse();
      expect(isHttpUrl('ftp://example.com/feed')).assertFalse();
      expect(isHttpUrl('https://user:pass@example.com/feed')).assertFalse();
      expect(isHttpUrl('https:///nohost')).assertFalse();
    });

    it('normalizesUrlsAndBuildsStableKeys', 0, () => {
      const a = normalizeUrl('https://Example.com/news/1/?utm_source=x&utm_medium=y#frag');
      const b = normalizeUrl('https://example.com/news/1');
      expect(a).assertEqual(b);
      expect(itemKeyFor('Title', 'https://example.com/news/1?utm_source=a#x', 100))
        .assertEqual(itemKeyFor('Other', 'https://example.com/news/1', 200));
      expect(itemKeyFor('Same title', '', 100)).assertEqual(itemKeyFor('same title', '', 100));
      expect(itemKeyFor('Title', '', 100) !== itemKeyFor('Title', '', 200)).assertTrue();
    });
  });

  describe('HtmlTextExtractor', () => {
    it('stripsMarkupAndDecodesEntities', 0, () => {
      const html = '<style>p{color:red}</style><p>Hello&nbsp;&amp; <b>World</b></p><script>x()</script>';
      expect(htmlToText(html, 100)).assertEqual('Hello & World');
      expect(decodeHtmlEntities('&#x4E2D;&#25991;&quot;')).assertEqual('中文"');
    });

    it('truncatesLongText', 0, () => {
      let raw = '';
      for (let i = 0; i < 30; i++) {
        raw += 'abcdefghij';
      }
      const text = htmlToText(raw, 20);
      expect(text.length <= 21).assertTrue();
      expect(text.endsWith('…')).assertTrue();
    });
  });

  describe('FeedParser', () => {
    it('parsesRssItemsWithCdataAndDates', 0, () => {
      const xml = '<?xml version="1.0"?><rss version="2.0"><channel>' +
        '<title><![CDATA[科技新闻]]></title>' +
        '<item><title>AI 新突破</title>' +
        '<link>https://example.com/news/1?utm_source=x</link>' +
        '<pubDate>Thu, 17 Dec 2026 08:00:00 GMT</pubDate>' +
        '<description><![CDATA[<p>第一条&nbsp;摘要</p>]]></description></item>' +
        '<item><title>第二条</title><link>https://example.com/news/2</link>' +
        '<description>普通摘要</description></item>' +
        '</channel></rss>';
      const feed = parseFeed(xml, 'https://example.com/feed.xml');
      expect(feed.title).assertEqual('科技新闻');
      expect(feed.items.length).assertEqual(2);
      expect(feed.items[0].title).assertEqual('AI 新突破');
      expect(feed.items[0].url).assertEqual('https://example.com/news/1?utm_source=x');
      expect(feed.items[0].source).assertEqual('科技新闻');
      expect(feed.items[0].snippet).assertEqual('第一条 摘要');
      expect(feed.items[0].publishedAt).assertEqual(Date.UTC(2026, 11, 17, 8, 0, 0));
      expect(feed.items[1].title).assertEqual('第二条');
      expect(feed.items[1].publishedAt).assertEqual(0);
      expect(feed.items[0].key !== feed.items[1].key).assertTrue();
    });

    it('parsesAtomEntries', 0, () => {
      const xml = '<?xml version="1.0"?><feed xmlns="http://www.w3.org/2005/Atom">' +
        '<title>Atom Source</title><entry><title>Atom 条目</title>' +
        '<link rel="self" href="https://example.com/self"/>' +
        '<link rel="alternate" href="https://example.com/atom/1"/>' +
        '<published>2026-12-17T08:00:00Z</published><summary>Atom 摘要</summary></entry></feed>';
      const feed = parseFeed(xml, 'https://example.com/atom.xml');
      expect(feed.title).assertEqual('Atom Source');
      expect(feed.items.length).assertEqual(1);
      expect(feed.items[0].url).assertEqual('https://example.com/atom/1');
      expect(feed.items[0].snippet).assertEqual('Atom 摘要');
      expect(feed.items[0].publishedAt).assertEqual(Date.UTC(2026, 11, 17, 8, 0, 0));
    });

    it('parsesJsonFeed', 0, () => {
      const json = '{"version":"https://jsonfeed.org/version/1.1","title":"JSON Feed","items":[' +
        '{"id":"1","url":"https://example.com/json/1","title":"JSON 条目",' +
        '"content_text":"JSON 摘要","date_published":"2026-12-17T08:00:00Z"}]}';
      const feed = parseFeed(json, 'https://example.com/feed.json');
      expect(feed.title).assertEqual('JSON Feed');
      expect(feed.items.length).assertEqual(1);
      expect(feed.items[0].title).assertEqual('JSON 条目');
      expect(feed.items[0].snippet).assertEqual('JSON 摘要');
      expect(feed.items[0].publishedAt).assertEqual(Date.UTC(2026, 11, 17, 8, 0, 0));
    });

    it('rejectsInvalidFeed', 0, () => {
      let threw = false;
      try {
        parseFeed('<html><body>not a feed</body></html>', 'https://example.com');
      } catch (err) {
        threw = true;
      }
      expect(threw).assertTrue();
    });
  });
}
