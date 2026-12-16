import { errorMessage } from '../common/CancelToken';
import { ChatMessage, MessageRole, MessageStatus, ToolCall } from '../domain/models/ChatMessage';
import { toolDisplayName } from '../domain/tools/AgentTool';
import { AgentController } from '../service/AgentController';
import { MOTION_FAST, MOTION_NORMAL, MotionReveal, motion, RunningMark } from './Motion';
import { ProunEmblem } from './ProunEmblem';
import { UI_INK, UI_INK_SOFT, UI_LINE_SOFT, UI_MUTED, UI_ON_INK, UI_PAPER, UI_PAPER_LIGHT, UI_RED, UI_RED_DARK } from './UiTheme';

/**
 * 对话视图：构成主义消息版面、工具调用块、确认面板与输入栏。
 */
@ComponentV2
export struct ChatView {
  @Require @Param controller: AgentController;
  @Local inputText: string = '';
  @Local shown: boolean = false;
  private scroller: Scroller = new Scroller();

  @Monitor('controller.messageVersion')
  onMessageVersionChanged(): void {
    this.scrollToBottom();
  }

  /**
   * 延迟滚动到底部，等待布局更新完成。
   */
  private scrollToBottom(): void {
    setTimeout(() => {
      try {
        this.scroller.scrollEdge(Edge.Bottom, { velocity: 4200 });
      } catch (err) {
      }
    }, 60);
  }

  /**
   * 发送消息或停止当前生成。
   */
  private async onSendTap(): Promise<void> {
    if (this.controller.running) {
      this.controller.stopRun();
      return;
    }
    const text = this.inputText;
    if (text.trim().length === 0) {
      return;
    }
    this.inputText = '';
    this.scrollToBottom();
    try {
      await this.controller.sendMessage(text);
    } catch (err) {
      this.inputText = text;
      this.getUIContext().getPromptAction().showToast({ message: errorMessage(err as Object), duration: 2500 });
    }
  }

  /**
   * 构造工具调用参数摘要。
   * @param call 工具调用。
   * @returns 参数摘要文本。
   */
  private describeCall(call: ToolCall): string {
    const raw = call.argumentsJson.trim();
    return raw.length > 0 ? raw : '{}';
  }

  build() {
    Column() {
      this.ContextStrip()
      Divider()
        .strokeWidth(2)
        .color(UI_INK)

      if (!this.controller.hasActiveConfig()) {
        MotionReveal() {
          this.ConfigHint()
        }
      }

      List({ scroller: this.scroller, space: 14 }) {
        if (this.controller.messages.length === 0 && !this.controller.running) {
          ListItem() {
            MotionReveal() {
              this.EmptyState()
            }
          }
        }
        ForEach(this.controller.messages, (item: ChatMessage) => {
          ListItem() {
            MotionReveal() {
              this.MessageItem(item)
            }
          }
        }, (item: ChatMessage) => item.id)
        if (this.controller.running) {
          ListItem() {
            MotionReveal() {
              this.StreamingItem()
            }
          }
        }
      }
      .layoutWeight(1)
      .width('100%')
      .padding({ left: 12, right: 12, top: 12, bottom: 12 })
      .scrollBar(BarState.Off)

      if (this.controller.errorText.length > 0) {
        MotionReveal() {
          this.ErrorBanner()
        }
      }
      if (this.controller.pendingConfirmation !== null) {
        MotionReveal() {
          this.ConfirmCard(this.controller.pendingConfirmation as ToolCall)
        }
      }
      this.InputBar()
    }
    .width('100%')
    .height('100%')
    .backgroundColor(UI_PAPER)
    .opacity(this.shown ? 1 : 0)
    .translate({ y: this.shown ? 0 : 10 })
    .animation(motion(MOTION_NORMAL))
    .onAppear(() => {
      this.shown = true;
    })
  }

  @Builder
  ContextStrip() {
    Row({ space: 8 }) {
      Column()
        .width(10)
        .height(10)
        .backgroundColor(this.controller.hasActiveConfig() ? UI_RED : UI_INK)
        .animation(motion(MOTION_FAST))
      Text('模型')
        .fontSize(10)
        .letterSpacing(1.5)
        .fontColor(UI_MUTED)
      Text(this.controller.getActiveConfigLabel())
        .fontSize(12)
        .fontWeight(FontWeight.Bold)
        .fontColor(UI_INK)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      Text(this.controller.hasActiveConfig() ? 'READY' : 'NO CONFIG')
        .fontSize(9)
        .letterSpacing(1.5)
        .fontColor(this.controller.hasActiveConfig() ? UI_RED : UI_MUTED)
        .animation(motion(MOTION_FAST))
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 9, bottom: 9 })
    .backgroundColor(UI_PAPER)
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  ConfigHint() {
    Column() {
      Row({ space: 10 }) {
        Column() {
          Text('!')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(UI_ON_INK)
        }
        .width(30)
        .height(30)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(UI_INK)
        .border({ width: 1, color: UI_INK })

        Text('尚未配置模型 — 请前往“设置”添加模型配置后再开始对话。')
          .fontSize(13)
          .fontColor(UI_ON_INK)
          .layoutWeight(1)
      }
      .width('100%')
      .padding(10)
      .backgroundColor(UI_RED)
      .border({ width: 2, color: UI_INK })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 10 })
  }

  @Builder
  EmptyState() {
    Column({ space: 14 }) {
      ProunEmblem({ emblemSize: 108, onDark: false })

      Text('PROUN')
        .fontSize(30)
        .fontWeight(FontWeight.Bold)
        .letterSpacing(6)
        .fontColor(UI_INK)

      Text('确认新事物的计划智能体')
        .fontSize(13)
        .letterSpacing(1)
        .fontColor(UI_MUTED)

      Divider()
        .strokeWidth(2)
        .color(UI_INK)
        .width(56)

      Column({ space: 8 }) {
        Row({ space: 8 }) {
          Column()
            .width(8)
            .height(8)
            .backgroundColor(UI_RED)
          Text('“明天早上 7 点叫我起床”')
            .fontSize(13)
            .fontColor(UI_INK)
        }
        .alignItems(VerticalAlign.Center)

        Row({ space: 8 }) {
          Column()
            .width(8)
            .height(8)
            .backgroundColor(UI_INK)
          Text('“给 13800138000 发条短信”')
            .fontSize(13)
            .fontColor(UI_INK)
        }
        .alignItems(VerticalAlign.Center)
      }
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 14, right: 14, top: 12, bottom: 12 })
      .backgroundColor(UI_PAPER_LIGHT)
      .border({ width: 1, color: UI_INK })
    }
    .width('100%')
    .padding({ top: 36, left: 12, right: 12 })
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  MessageItem(item: ChatMessage) {
    Column() {
      if (item.role === MessageRole.USER) {
        this.UserMessage(item)
      } else if (item.role === MessageRole.TOOL) {
        this.ToolResultCard(item)
      } else {
        this.AssistantCard(item)
      }
    }
    .width('100%')
  }

  @Builder
  UserMessage(item: ChatMessage) {
    Row() {
      Blank()
      Text(item.content)
        .fontSize(15)
        .lineHeight(22)
        .fontWeight(FontWeight.Medium)
        .fontColor(UI_ON_INK)
        .padding({ left: 14, right: 14, top: 11, bottom: 11 })
        .backgroundColor(UI_INK)
        .constraintSize({ maxWidth: '82%' })
        .shadow({ radius: 1, color: UI_RED, offsetX: 4, offsetY: 4 })
    }
    .width('100%')
    .justifyContent(FlexAlign.End)
    .padding({ right: 4, bottom: 4 })
  }

  @Builder
  AssistantCard(item: ChatMessage) {
    Column() {
      Column() {
        Row({ space: 8 }) {
          Column()
            .width(8)
            .height(8)
            .backgroundColor(UI_RED)
          Text('PROUN')
            .fontSize(10)
            .fontWeight(FontWeight.Bold)
            .letterSpacing(2)
            .fontColor(UI_INK)
          Text('/ 助手')
            .fontSize(10)
            .letterSpacing(1)
            .fontColor(UI_MUTED)
          Blank()
          if (item.status === MessageStatus.INTERRUPTED) {
            Text('已中断')
              .fontSize(10)
              .letterSpacing(1)
              .fontColor(UI_RED)
          }
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 8, bottom: 7 })
        .backgroundColor(UI_PAPER)
        .alignItems(VerticalAlign.Center)

        Divider()
          .strokeWidth(1)
          .color(UI_INK)

        Column({ space: 8 }) {
          if (item.toolCalls.length > 0) {
            ForEach(item.toolCalls, (call: ToolCall) => {
              this.ToolCallChip(call)
            }, (call: ToolCall) => call.id)
          }
          if (item.content.length > 0) {
            Text(item.content)
              .fontSize(15)
              .lineHeight(22)
              .fontColor(UI_INK)
              .width('100%')
          }
        }
        .width('100%')
        .padding(12)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .backgroundColor(UI_PAPER_LIGHT)
      .border({ width: 2, color: UI_INK })
      .shadow({ radius: 1, color: UI_INK, offsetX: 4, offsetY: 4 })
    }
    .width('100%')
    .padding({ right: 4, bottom: 4 })
  }

  @Builder
  ToolCallChip(call: ToolCall) {
    Column({ space: 5 }) {
      Row({ space: 6 }) {
        Text('TOOL')
          .fontSize(9)
          .fontWeight(FontWeight.Bold)
          .letterSpacing(1)
          .fontColor(UI_ON_INK)
          .padding({ left: 5, right: 5, top: 2, bottom: 2 })
          .backgroundColor(UI_RED)
        Text(toolDisplayName(call.name))
          .fontSize(12)
          .fontWeight(FontWeight.Bold)
          .fontColor(UI_INK)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(this.describeCall(call))
        .fontSize(11)
        .lineHeight(16)
        .fontColor(UI_INK_SOFT)
        .width('100%')
        .maxLines(4)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .padding(8)
    .backgroundColor(UI_PAPER)
    .border({ width: 1, color: UI_INK })
  }

  @Builder
  ToolResultCard(item: ChatMessage) {
    Column() {
      Column() {
        Row({ space: 8 }) {
          Column()
            .width(8)
            .height(8)
            .backgroundColor(UI_ON_INK)
          Text(item.status === MessageStatus.ERROR ? 'ERROR / 工具失败' : 'OBSERVE / 工具结果')
            .fontSize(10)
            .fontWeight(FontWeight.Bold)
            .letterSpacing(1.5)
            .fontColor(UI_ON_INK)
          Blank()
          Text(toolDisplayName(item.toolName))
            .fontSize(11)
            .fontWeight(FontWeight.Bold)
            .fontColor(UI_ON_INK)
            .maxLines(1)
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 8, bottom: 8 })
        .backgroundColor(item.status === MessageStatus.ERROR ? UI_RED : UI_INK)
        .alignItems(VerticalAlign.Center)

        Text(item.content)
          .fontSize(13)
          .lineHeight(19)
          .fontColor(UI_INK)
          .width('100%')
          .padding(12)
      }
      .width('100%')
      .backgroundColor(UI_PAPER_LIGHT)
      .border({ width: 2, color: item.status === MessageStatus.ERROR ? UI_RED : UI_INK })
      .shadow({
        radius: 1,
        color: item.status === MessageStatus.ERROR ? UI_RED : UI_INK,
        offsetX: 4,
        offsetY: 4
      })
    }
    .width('100%')
    .padding({ right: 4, bottom: 4 })
  }

  @Builder
  StreamingItem() {
    Column() {
      Column() {
        Row({ space: 8 }) {
          RunningMark({ markSize: 10 })
          Text(this.controller.runningStatus.length > 0 ? this.controller.runningStatus : '思考中…')
            .fontSize(11)
            .fontWeight(FontWeight.Bold)
            .letterSpacing(1)
            .fontColor(UI_ON_INK)
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 8, bottom: 8 })
        .backgroundColor(UI_INK)
        .alignItems(VerticalAlign.Center)

        if (this.controller.streamingText.length > 0) {
          Text(this.controller.streamingText)
            .fontSize(15)
            .lineHeight(22)
            .fontColor(UI_INK)
            .width('100%')
            .padding(12)
        } else {
          Row({ space: 6 }) {
            Column()
              .width(10)
              .height(10)
              .backgroundColor(UI_RED)
            Column()
              .width(10)
              .height(10)
              .backgroundColor(UI_INK)
            Column()
              .width(10)
              .height(10)
              .backgroundColor(UI_LINE_SOFT)
          }
          .width('100%')
          .padding(14)
          .justifyContent(FlexAlign.Start)
        }
      }
      .width('100%')
      .backgroundColor(UI_PAPER_LIGHT)
      .border({ width: 2, color: UI_INK })
      .shadow({ radius: 1, color: UI_RED, offsetX: 4, offsetY: 4 })
    }
    .width('100%')
    .padding({ right: 4, bottom: 4 })
  }

  @Builder
  ErrorBanner() {
    Column() {
      Row({ space: 10 }) {
        Column() {
          Text('!')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(UI_ON_INK)
        }
        .width(34)
        .height(34)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(UI_RED)
        .border({ width: 2, color: UI_INK })

        Text(this.controller.errorText)
          .fontSize(13)
          .lineHeight(18)
          .fontColor(UI_RED_DARK)
          .layoutWeight(1)

        Button('关闭')
          .type(ButtonType.Normal)
          .borderRadius(0)
          .height(30)
          .fontSize(11)
          .fontColor(UI_INK)
          .backgroundColor(UI_PAPER)
          .border({ width: 1, color: UI_INK })
          .onClick(() => {
            this.controller.clearError();
          })
      }
      .width('100%')
      .padding(10)
      .backgroundColor(UI_PAPER_LIGHT)
      .border({ width: 2, color: UI_RED })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({ left: 12, right: 12, bottom: 10 })
  }

  @Builder
  ConfirmCard(call: ToolCall) {
    Column() {
      Column() {
        Row({ space: 8 }) {
          Column()
            .width(8)
            .height(8)
            .backgroundColor(UI_ON_INK)
          Text('ACTION / 需要确认')
            .fontSize(10)
            .fontWeight(FontWeight.Bold)
            .letterSpacing(1.5)
            .fontColor(UI_ON_INK)
          Blank()
          Text(toolDisplayName(call.name))
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor(UI_ON_INK)
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 8, bottom: 8 })
        .backgroundColor(UI_INK)
        .alignItems(VerticalAlign.Center)

        Divider()
          .strokeWidth(1)
          .color(UI_INK)

        Column({ space: 10 }) {
          Text(this.describeCall(call))
            .fontSize(12)
            .lineHeight(18)
            .fontColor(UI_INK)
            .width('100%')
            .maxLines(5)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .padding(10)
            .backgroundColor(UI_PAPER)
            .border({ width: 1, color: UI_INK })

          Row({ space: 10 }) {
            Button('拒绝')
              .type(ButtonType.Normal)
              .borderRadius(0)
              .layoutWeight(1)
              .height(42)
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .backgroundColor(UI_PAPER_LIGHT)
              .fontColor(UI_INK)
              .border({ width: 2, color: UI_INK })
              .onClick(() => {
                this.controller.confirmPending(false);
              })
            Button('允许执行')
              .type(ButtonType.Normal)
              .borderRadius(0)
              .layoutWeight(1)
              .height(42)
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .backgroundColor(UI_RED)
              .fontColor(UI_ON_INK)
              .border({ width: 2, color: UI_INK })
              .onClick(() => {
                this.controller.confirmPending(true);
              })
          }
          .width('100%')
        }
        .width('100%')
        .padding(12)
      }
      .width('100%')
      .backgroundColor(UI_PAPER_LIGHT)
      .border({ width: 2, color: UI_INK })
      .shadow({ radius: 1, color: UI_RED, offsetX: 5, offsetY: 5 })
    }
    .width('100%')
    .padding({ left: 12, right: 12, bottom: 10 })
  }

  @Builder
  InputBar() {
    Column() {
      Divider()
        .strokeWidth(2)
        .color(UI_INK)

      Row({ space: 8 }) {
        TextInput({
          text: this.inputText,
          placeholder: this.controller.hasActiveConfig() ? '描述你的任务，例如：明天早上 7 点叫我起床' : '请先在设置中配置模型'
        })
          .layoutWeight(1)
          .height(46)
          .backgroundColor(UI_PAPER_LIGHT)
          .borderRadius(0)
          .border({ width: 2, color: UI_INK })
          .fontSize(14)
          .fontColor(UI_INK)
          .placeholderColor(UI_MUTED)
          .enterKeyType(EnterKeyType.Send)
          .enabled(!this.controller.running)
          .opacity(this.controller.running ? 0.55 : 1)
          .animation(motion(MOTION_FAST))
          .onChange((value: string) => {
            this.inputText = value;
          })
          .onSubmit(() => {
            this.onSendTap();
          })

        Button(this.controller.running ? '停止' : '发送')
          .type(ButtonType.Normal)
          .borderRadius(0)
          .height(46)
          .width(76)
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .backgroundColor(this.controller.running ? UI_RED : UI_INK)
          .fontColor(UI_ON_INK)
          .border({ width: 2, color: UI_INK })
          .enabled(this.controller.running ||
            (this.inputText.trim().length > 0 && this.controller.hasActiveConfig()))
          .opacity(this.controller.running ||
            (this.inputText.trim().length > 0 && this.controller.hasActiveConfig()) ? 1 : 0.4)
          .animation(motion(MOTION_FAST))
          .onClick(() => {
            this.onSendTap();
          })
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 10, bottom: 12 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .backgroundColor(UI_PAPER)
  }
}
