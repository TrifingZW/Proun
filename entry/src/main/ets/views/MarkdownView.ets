import { common, Want } from '@kit.AbilityKit';
import {
  MarkdownBlock,
  MarkdownBlockType,
  MarkdownInline,
  MarkdownListItem,
  parseInlineMarkdown,
  parseMarkdown
} from '../common/MarkdownParser';
import { isHttpUrl, stableHash } from '../common/WebUrl';
import { UI_INK, UI_LINE_SOFT, UI_MUTED, UI_ON_INK, UI_PAPER, UI_PAPER_LIGHT, UI_RED, UI_RED_DARK } from './UiTheme';

/**
 * 本地 Markdown 渲染视图：支持标题、段落、行内样式、链接、图片、引用、列表、任务列表、代码块、表格与分隔线。
 */
@ComponentV2
export struct MarkdownView {
  @Param source: string = '';
  @Param compact: boolean = false;

  /**
   * 安全解析 Markdown，失败时降级为纯段落。
   * @returns 块节点列表。
   */
  private blocks(): MarkdownBlock[] {
    try {
      return parseMarkdown(this.source);
    } catch (err) {
      const fallback = new MarkdownBlock(MarkdownBlockType.PARAGRAPH);
      fallback.text = this.source;
      return [fallback];
    }
  }

  private baseSize(): number {
    return this.compact ? 12 : 14;
  }

  private baseLineHeight(): number {
    return this.compact ? 18 : 22;
  }

  private blockGap(): number {
    return this.compact ? 6 : 9;
  }

  private headingSize(level: number): number {
    if (this.compact) {
      const sizes: number[] = [17, 16, 15, 14, 13, 12];
      const index = level >= 1 && level <= 6 ? level - 1 : 0;
      return sizes[index];
    }
    const sizes: number[] = [22, 20, 18, 16, 15, 14];
    const index = level >= 1 && level <= 6 ? level - 1 : 0;
    return sizes[index];
  }

  /**
   * 生成块内容签名用于强制更新。
   * @param block 块节点。
   * @returns 签名字符串。
   */
  private blockSignature(block: MarkdownBlock): string {
    let signature = `${block.type}|${block.level}|${block.text}|${block.language}|${block.code}|${block.url}|` +
      `${block.headers.join('|')}|${block.aligns.join('|')}|${block.rows.length}|${block.items.length}`;
    for (let i = 0; i < block.items.length; i++) {
      const item = block.items[i];
      signature += `|${item.depth}:${item.text}:${item.checked}:${item.marker}`;
    }
    for (let i = 0; i < block.nested.length; i++) {
      signature += `|nested:${this.blockSignature(block.nested[i])}`;
    }
    return signature;
  }

  private blockKey(block: MarkdownBlock, index: number): string {
    return `${index}_${block.type}_${stableHash(this.blockSignature(block))}`;
  }

  /**
   * 打开 Markdown 链接。
   * @param url 目标地址。
   */
  private openLink(url: string): void {
    if (!isHttpUrl(url)) {
      return;
    }
    try {
      const host = this.getUIContext().getHostContext();
      if (host === undefined) {
        return;
      }
      const context = host as common.UIAbilityContext;
      const want: Want = {
        action: 'ohos.want.action.viewData',
        uri: url
      };
      context.startAbility(want).catch((_err: Object) => {
      });
    } catch (err) {
    }
  }

  /**
   * 计算文本显示宽度（中文按 2 个字符计）。
   * @param text 文本。
   * @returns 加权长度。
   */
  private displayUnits(text: string): number {
    let units = 0;
    for (let i = 0; i < text.length; i++) {
      units += text.charCodeAt(i) > 127 ? 2 : 1;
    }
    return units;
  }

  private tableColumnWidth(block: MarkdownBlock, column: number): number {
    let maxUnits = 0;
    if (column < block.headers.length) {
      maxUnits = this.displayUnits(block.headers[column]);
    }
    for (let r = 0; r < block.rows.length; r++) {
      const row = block.rows[r];
      if (column < row.length) {
        const units = this.displayUnits(row[column]);
        if (units > maxUnits) {
          maxUnits = units;
        }
      }
    }
    const unitWidth = this.compact ? 6 : 7;
    let width = maxUnits * unitWidth + 20;
    if (width < 56) {
      width = 56;
    }
    if (width > 210) {
      width = 210;
    }
    return width;
  }

  private tableTotalWidth(block: MarkdownBlock): number {
    let total = 0;
    for (let c = 0; c < block.headers.length; c++) {
      total += this.tableColumnWidth(block, c);
    }
    return total;
  }

  private cellTextAlign(block: MarkdownBlock, column: number): TextAlign {
    if (column < block.aligns.length) {
      if (block.aligns[column] === 'center') {
        return TextAlign.Center;
      }
      if (block.aligns[column] === 'right') {
        return TextAlign.End;
      }
    }
    return TextAlign.Start;
  }

  private cellHorizontalAlign(block: MarkdownBlock, column: number): HorizontalAlign {
    if (column < block.aligns.length) {
      if (block.aligns[column] === 'center') {
        return HorizontalAlign.Center;
      }
      if (block.aligns[column] === 'right') {
        return HorizontalAlign.End;
      }
    }
    return HorizontalAlign.Start;
  }

  build() {
    Column({ space: this.blockGap() }) {
      ForEach(this.blocks(), (block: MarkdownBlock, index: number) => {
        this.RenderBlock(block)
      }, (block: MarkdownBlock, index: number) => this.blockKey(block, index))
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  RenderBlock(block: MarkdownBlock) {
    if (block.type === MarkdownBlockType.HEADING) {
      this.HeadingBlock(block)
    } else if (block.type === MarkdownBlockType.CODE) {
      this.CodeBlock(block)
    } else if (block.type === MarkdownBlockType.QUOTE) {
      this.QuoteBlock(block)
    } else if (block.type === MarkdownBlockType.LIST) {
      this.ListBlock(block)
    } else if (block.type === MarkdownBlockType.TABLE) {
      this.TableBlock(block)
    } else if (block.type === MarkdownBlockType.RULE) {
      Row()
        .width('100%')
        .height(2)
        .backgroundColor(UI_INK)
        .margin({ top: 2, bottom: 2 })
    } else if (block.type === MarkdownBlockType.IMAGE) {
      this.ImageBlock(block)
    } else {
      this.InlineText(block.text, this.baseSize(), UI_INK, false, this.baseLineHeight(), TextAlign.Start)
    }
  }

  @Builder
  InlineText(text: string, size: number, color: string, boldDefault: boolean, lineHeight: number,
    textAlign: TextAlign) {
    Text() {
      ForEach(parseInlineMarkdown(text), (segment: MarkdownInline) => {
        if (segment.code) {
          Span(segment.text)
            .fontFamily('monospace')
            .fontColor(UI_RED_DARK)
            .fontWeight(segment.bold || boldDefault ? FontWeight.Bold : FontWeight.Normal)
            .fontStyle(segment.italic ? FontStyle.Italic : FontStyle.Normal)
            .decoration({
              type: segment.strike ? TextDecorationType.LineThrough :
                (segment.linkUrl.length > 0 ? TextDecorationType.Underline : TextDecorationType.None),
              color: segment.linkUrl.length > 0 ? UI_RED : UI_RED_DARK
            })
            .textBackgroundStyle({ color: UI_PAPER, radius: 0 })
            .onClick(() => {
              if (segment.linkUrl.length > 0) {
                this.openLink(segment.linkUrl);
              }
            })
        } else {
          Span(segment.text)
            .fontColor(segment.linkUrl.length > 0 ? UI_RED : color)
            .fontWeight(segment.bold || boldDefault ? FontWeight.Bold : FontWeight.Normal)
            .fontStyle(segment.italic ? FontStyle.Italic : FontStyle.Normal)
            .decoration({
              type: segment.strike ? TextDecorationType.LineThrough :
                (segment.linkUrl.length > 0 ? TextDecorationType.Underline : TextDecorationType.None),
              color: segment.linkUrl.length > 0 ? UI_RED : color
            })
            .onClick(() => {
              if (segment.linkUrl.length > 0) {
                this.openLink(segment.linkUrl);
              }
            })
        }
      }, (segment: MarkdownInline, index: number) =>
        `${index}_${segment.text.length}_${segment.linkUrl}_${segment.bold}_${segment.italic}_${segment.code}`)
    }
    .width('100%')
    .fontSize(size)
    .lineHeight(lineHeight)
    .fontColor(color)
    .textAlign(textAlign)
    .copyOption(CopyOptions.LocalDevice)
  }

  @Builder
  HeadingBlock(block: MarkdownBlock) {
    Column({ space: 4 }) {
      this.InlineText(block.text, this.headingSize(block.level), UI_INK, true,
        this.headingSize(block.level) + 6, TextAlign.Start)
      if (block.level <= 2) {
        Row()
          .width(36)
          .height(3)
          .backgroundColor(UI_RED)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  CodeBlock(block: MarkdownBlock) {
    Column() {
      Row() {
        Text(block.language.length > 0 ? block.language.toUpperCase() : 'CODE')
          .fontSize(9)
          .fontWeight(FontWeight.Bold)
          .letterSpacing(1.2)
          .fontColor(UI_ON_INK)
      }
      .width('100%')
      .padding({ left: 10, right: 10, top: 6, bottom: 6 })
      .backgroundColor(UI_INK)

      Text(block.code)
        .width('100%')
        .padding(10)
        .fontSize(this.compact ? 11 : 12)
        .lineHeight(this.compact ? 17 : 19)
        .fontFamily('monospace')
        .fontColor(UI_INK)
        .backgroundColor(UI_PAPER)
        .copyOption(CopyOptions.LocalDevice)
    }
    .width('100%')
    .backgroundColor(UI_PAPER_LIGHT)
    .border({ width: 1, color: UI_INK })
  }

  @Builder
  QuoteBlock(block: MarkdownBlock) {
    Column({ space: this.compact ? 4 : 6 }) {
      ForEach(block.nested, (child: MarkdownBlock, index: number) => {
        this.RenderBlock(child)
      }, (child: MarkdownBlock, index: number) => `q_${this.blockKey(child, index)}`)
    }
    .width('100%')
    .padding({ left: 10, right: 10, top: 8, bottom: 8 })
    .backgroundColor(UI_PAPER)
    .border({ width: 2, color: UI_RED })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  ListBlock(block: MarkdownBlock) {
    Column({ space: this.compact ? 5 : 7 }) {
      ForEach(block.items, (item: MarkdownListItem, index: number) => {
        Row({ space: 8 }) {
          if (item.checked >= 0) {
            Column() {
              if (item.checked === 1) {
                Column()
                  .width(7)
                  .height(7)
                  .backgroundColor(UI_RED)
              }
            }
            .width(14)
            .height(14)
            .justifyContent(FlexAlign.Center)
            .alignItems(HorizontalAlign.Center)
            .backgroundColor(UI_PAPER)
            .border({ width: 2, color: UI_INK })
            .margin({ top: 3 })
          } else if (item.ordered) {
            Text(item.marker)
              .fontSize(this.baseSize())
              .fontWeight(FontWeight.Bold)
              .fontColor(UI_RED)
              .lineHeight(this.baseLineHeight())
              .margin({ top: 1 })
          } else {
            Column()
              .width(6)
              .height(6)
              .backgroundColor(UI_RED)
              .margin({ top: 7 })
          }

          Column() {
            this.InlineText(item.text, this.baseSize(), UI_INK, false, this.baseLineHeight(), TextAlign.Start)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .padding({ left: item.depth * 16 })
        .alignItems(VerticalAlign.Top)
      }, (item: MarkdownListItem, index: number) =>
        `${index}_${item.depth}_${item.checked}_${stableHash(item.text)}_${item.marker}`)
    }
    .width('100%')
  }

  @Builder
  TableBlock(block: MarkdownBlock) {
    Scroll() {
      Column() {
        Row() {
          ForEach(block.headers, (header: string, column: number) => {
            Column() {
              this.InlineText(header, this.compact ? 11 : 12, UI_ON_INK, true,
                this.compact ? 16 : 18, this.cellTextAlign(block, column))
            }
            .width(this.tableColumnWidth(block, column))
            .padding({ left: 8, right: 8, top: 6, bottom: 6 })
            .backgroundColor(UI_INK)
            .border({ width: 1, color: UI_INK })
            .alignItems(this.cellHorizontalAlign(block, column))
          }, (header: string, column: number) => `th_${column}_${stableHash(header)}`)
        }
        .width(this.tableTotalWidth(block))
        .alignItems(VerticalAlign.Top)

        ForEach(block.rows, (row: Array<string>, rowIndex: number) => {
          Row() {
            ForEach(row, (cell: string, column: number) => {
              Column() {
                this.InlineText(cell, this.compact ? 11 : 12, UI_INK, false,
                  this.compact ? 16 : 18, this.cellTextAlign(block, column))
              }
              .width(this.tableColumnWidth(block, column))
              .padding({ left: 8, right: 8, top: 5, bottom: 5 })
              .backgroundColor(rowIndex % 2 === 0 ? UI_PAPER_LIGHT : UI_PAPER)
              .border({ width: 1, color: UI_LINE_SOFT })
              .alignItems(this.cellHorizontalAlign(block, column))
            }, (cell: string, column: number) => `td_${rowIndex}_${column}_${stableHash(cell)}`)
          }
          .width(this.tableTotalWidth(block))
          .alignItems(VerticalAlign.Top)
        }, (row: Array<string>, rowIndex: number) =>
          `tr_${rowIndex}_${stableHash(row.join('|'))}`)
      }
      .width(this.tableTotalWidth(block))
      .backgroundColor(UI_PAPER_LIGHT)
      .border({ width: 1, color: UI_INK })
    }
    .width('100%')
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
  }

  @Builder
  ImageBlock(block: MarkdownBlock) {
    Column({ space: 4 }) {
      if (isHttpUrl(block.url)) {
        Image(block.url)
          .width('100%')
          .height(this.compact ? 150 : 190)
          .objectFit(ImageFit.Contain)
          .backgroundColor(UI_PAPER)
          .border({ width: 1, color: UI_INK })
          .onClick(() => {
            this.openLink(block.url);
          })
      } else {
        Text(block.text.length > 0 ? `[图片: ${block.text}]` : '[图片]')
          .fontSize(this.compact ? 11 : 12)
          .fontColor(UI_MUTED)
          .padding(8)
          .width('100%')
          .backgroundColor(UI_PAPER)
          .border({ width: 1, color: UI_INK })
      }
      if (block.text.length > 0) {
        Text(block.text)
          .fontSize(this.compact ? 10 : 11)
          .fontColor(UI_MUTED)
          .width('100%')
      }
    }
    .width('100%')
  }
}
