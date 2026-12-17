import { describe, expect, it } from '@ohos/hypium';
import {
  MarkdownBlock,
  MarkdownBlockType,
  MarkdownInline,
  MarkdownListItem,
  parseInlineMarkdown,
  parseMarkdown
} from '../main/ets/common/MarkdownParser';

function findSegment(segments: MarkdownInline[], text: string): MarkdownInline | null {
  for (let i = 0; i < segments.length; i++) {
    if (segments[i].text === text) {
      return segments[i];
    }
  }
  return null;
}

export default function markdownParserTest() {
  describe('MarkdownParser', () => {
    it('parsesHeadingsAndRules', 0, () => {
      const blocks = parseMarkdown('# 一级标题\n### 三级标题 ###\n---\n后文');
      expect(blocks.length).assertEqual(4);
      expect(blocks[0].type).assertEqual(MarkdownBlockType.HEADING);
      expect(blocks[0].level).assertEqual(1);
      expect(blocks[0].text).assertEqual('一级标题');
      expect(blocks[1].level).assertEqual(3);
      expect(blocks[1].text).assertEqual('三级标题');
      expect(blocks[2].type).assertEqual(MarkdownBlockType.RULE);
      expect(blocks[3].type).assertEqual(MarkdownBlockType.PARAGRAPH);
      expect(blocks[3].text).assertEqual('后文');
    });

    it('parsesInlineStylesAndLinks', 0, () => {
      const segments = parseInlineMarkdown(
        '普通 **粗体** *斜体* ***粗斜*** ~~删除~~ `code` [链接](https://example.com/a) 结束'
      );
      const bold = findSegment(segments, '粗体');
      expect(bold !== null && bold.bold && !bold.italic).assertTrue();
      const italic = findSegment(segments, '斜体');
      expect(italic !== null && italic.italic && !italic.bold).assertTrue();
      const both = findSegment(segments, '粗斜');
      expect(both !== null && both.bold && both.italic).assertTrue();
      const strike = findSegment(segments, '删除');
      expect(strike !== null && strike.strike).assertTrue();
      const code = findSegment(segments, 'code');
      expect(code !== null && code.code).assertTrue();
      const link = findSegment(segments, '链接');
      expect(link !== null && link.linkUrl === 'https://example.com/a').assertTrue();
      expect(findSegment(segments, '****') === null).assertTrue();
    });

    it('handlesEscapesEscapedAndAutolinks', 0, () => {
      const escaped = parseInlineMarkdown('\\*不是斜体\\*');
      expect(escaped.length).assertEqual(1);
      expect(escaped[0].text).assertEqual('*不是斜体*');
      expect(escaped[0].italic).assertFalse();

      const link = parseInlineMarkdown('<https://example.com/x>');
      expect(link.length).assertEqual(1);
      expect(link[0].linkUrl).assertEqual('https://example.com/x');

      const bare = parseInlineMarkdown('访问 https://example.com/news 获取');
      const urlSeg = findSegment(bare, 'https://example.com/news');
      expect(urlSeg !== null && urlSeg.linkUrl === 'https://example.com/news').assertTrue();
    });

    it('parsesInlineImageAsReference', 0, () => {
      const segments = parseInlineMarkdown('看图 ![示例图](https://example.com/a.png) 结束');
      const imageSeg = findSegment(segments, '[图片: 示例图]');
      expect(imageSeg !== null && imageSeg.linkUrl === 'https://example.com/a.png').assertTrue();
    });

    it('parsesFencedCodeBlocks', 0, () => {
      const blocks = parseMarkdown('```ts\nconst a = 1;\nconsole.log(a);\n```\n后文段落');
      expect(blocks.length).assertEqual(2);
      expect(blocks[0].type).assertEqual(MarkdownBlockType.CODE);
      expect(blocks[0].language).assertEqual('ts');
      expect(blocks[0].code).assertEqual('const a = 1;\nconsole.log(a);');
      expect(blocks[1].text).assertEqual('后文段落');
    });

    it('keepsUnclosedFenceAsCode', 0, () => {
      const blocks = parseMarkdown('```\nline1\nline2');
      expect(blocks.length).assertEqual(1);
      expect(blocks[0].type).assertEqual(MarkdownBlockType.CODE);
      expect(blocks[0].code).assertEqual('line1\nline2');
    });

    it('parsesBlockquotesWithNestedMarkdown', 0, () => {
      const blocks = parseMarkdown('> 引用 **重点**\n> 第二行\n\n后文');
      expect(blocks.length).assertEqual(2);
      expect(blocks[0].type).assertEqual(MarkdownBlockType.QUOTE);
      expect(blocks[0].nested.length).assertEqual(1);
      expect(blocks[0].nested[0].type).assertEqual(MarkdownBlockType.PARAGRAPH);
      expect(blocks[0].nested[0].text).assertEqual('引用 **重点**\n第二行');
      expect(blocks[1].text).assertEqual('后文');
    });

    it('parsesNestedUnorderedLists', 0, () => {
      const blocks = parseMarkdown('- 第一项\n- 第二项\n  - 嵌套项\n- 第三项');
      expect(blocks.length).assertEqual(1);
      expect(blocks[0].type).assertEqual(MarkdownBlockType.LIST);
      const items: MarkdownListItem[] = blocks[0].items;
      expect(items.length).assertEqual(4);
      expect(items[0].text).assertEqual('第一项');
      expect(items[0].depth).assertEqual(0);
      expect(items[0].ordered).assertFalse();
      expect(items[2].text).assertEqual('嵌套项');
      expect(items[2].depth).assertEqual(1);
      expect(items[3].depth).assertEqual(0);
    });

    it('parsesOrderedAndTaskLists', 0, () => {
      const orderedBlocks = parseMarkdown('1. 一\n2. 二');
      const ordered = orderedBlocks[0].items;
      expect(ordered.length).assertEqual(2);
      expect(ordered[0].ordered).assertTrue();
      expect(ordered[0].marker).assertEqual('1.');
      expect(ordered[1].marker).assertEqual('2.');

      const taskBlocks = parseMarkdown('- [ ] 待办\n- [x] 已完成');
      const tasks = taskBlocks[0].items;
      expect(tasks.length).assertEqual(2);
      expect(tasks[0].checked).assertEqual(0);
      expect(tasks[0].text).assertEqual('待办');
      expect(tasks[1].checked).assertEqual(1);
      expect(tasks[1].text).assertEqual('已完成');
    });

    it('parsesTablesWithAlignment', 0, () => {
      const md = '| 名称 | 数量 | 备注 |\n| :--- | ---: | :---: |\n| 苹果 | 3 | **红** |\n| 香蕉 | 12 | 黄 |';
      const blocks = parseMarkdown(md);
      expect(blocks.length).assertEqual(1);
      const table: MarkdownBlock = blocks[0];
      expect(table.type).assertEqual(MarkdownBlockType.TABLE);
      expect(table.headers.length).assertEqual(3);
      expect(table.headers[0]).assertEqual('名称');
      expect(table.aligns[0]).assertEqual('left');
      expect(table.aligns[1]).assertEqual('right');
      expect(table.aligns[2]).assertEqual('center');
      expect(table.rows.length).assertEqual(2);
      expect(table.rows[0][2]).assertEqual('**红**');
      expect(table.rows[1][1]).assertEqual('12');
    });

    it('parsesStandaloneImageAndParagraphBreaks', 0, () => {
      const blocks = parseMarkdown('![示例](https://example.com/a.png)\n\n第一行\n第二行\\\n第三行');
      expect(blocks.length).assertEqual(2);
      expect(blocks[0].type).assertEqual(MarkdownBlockType.IMAGE);
      expect(blocks[0].text).assertEqual('示例');
      expect(blocks[0].url).assertEqual('https://example.com/a.png');
      expect(blocks[1].type).assertEqual(MarkdownBlockType.PARAGRAPH);
      expect(blocks[1].text).assertEqual('第一行\n第二行\n第三行');
    });

    it('handlesMalformedMarkdownSafely', 0, () => {
      const blocks = parseMarkdown('**未闭合 *斜体 [链接](');
      expect(blocks.length).assertEqual(1);
      const segments = parseInlineMarkdown('**未闭合 *斜体 [链接](');
      expect(segments.length > 0).assertTrue();
      expect(parseMarkdown('').length).assertEqual(0);
    });
  });
}
