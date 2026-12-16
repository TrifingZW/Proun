import { errorMessage } from '../common/CancelToken';
import { ChatMessage, MessageRole, MessageStatus, ToolCall } from '../domain/models/ChatMessage';
import { toolDisplayName } from '../domain/tools/AgentTool';
import { AgentController } from '../service/AgentController';
import { UI_BG, UI_BORDER, UI_CARD, UI_DANGER, UI_ERROR, UI_ERROR_BG, UI_ERROR_BORDER, UI_PRIMARY, UI_PRIMARY_SOFT, UI_SUBTLE, UI_TEXT } from './UiTheme';

/**
 * 对话视图：展示消息、工具调用卡片、流式输出、工具确认与输入栏。
 */
@ComponentV2
export struct ChatView {
  @Require @Param controller: AgentController;
  @Local inputText: string = '';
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
        this.scroller.scrollEdge(Edge.Bottom);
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
      if (!this.controller.hasActiveConfig()) {
        this.ConfigHint()
      }
      List({ scroller: this.scroller, space: 12 }) {
        if (this.controller.messages.length === 0 && !this.controller.running) {
          ListItem() {
            this.EmptyState()
          }
        }
        ForEach(this.controller.messages, (item: ChatMessage) => {
          ListItem() {
            this.MessageItem(item)
          }
        }, (item: ChatMessage) => item.id)
        if (this.controller.running) {
          ListItem() {
            this.StreamingItem()
          }
        }
      }
      .layoutWeight(1)
      .width('100%')
      .padding({ left: 12, right: 12, top: 10, bottom: 10 })
      .scrollBar(BarState.Off)

      if (this.controller.errorText.length > 0) {
        this.ErrorBanner()
      }
      if (this.controller.pendingConfirmation !== null) {
        this.ConfirmCard(this.controller.pendingConfirmation as ToolCall)
      }
      this.InputBar()
    }
    .width('100%')
    .height('100%')
    .backgroundColor(UI_BG)
  }

  @Builder
  ConfigHint() {
    Column() {
      Text('尚未配置模型，请前往“设置”添加模型配置后再开始对话。')
        .fontSize(13)
        .fontColor(UI_PRIMARY)
        .width('100%')
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 8, bottom: 0 })
  }

  @Builder
  EmptyState() {
    Column({ space: 10 }) {
      Text('Proun')
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .fontColor(UI_TEXT)
      Text('描述你的意图，我会通过系统工具帮你完成。')
        .fontSize(14)
        .fontColor(UI_SUBTLE)
        .textAlign(TextAlign.Center)
      Text('试试：明天早上 7 点叫我起床、给 13800138000 发条短信')
        .fontSize(12)
        .fontColor(UI_SUBTLE)
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .padding({ top: 90, left: 24, right: 24 })
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  MessageItem(item: ChatMessage) {
    Column() {
      if (item.role === MessageRole.USER) {
        Row() {
          Blank()
          Text(item.content)
            .fontSize(15)
            .lineHeight(22)
            .fontColor('#FFFFFF')
            .padding({ left: 12, right: 12, top: 10, bottom: 10 })
            .backgroundColor(UI_PRIMARY)
            .borderRadius(14)
            .constraintSize({ maxWidth: '82%' })
        }
        .width('100%')
        .justifyContent(FlexAlign.End)
      } else if (item.role === MessageRole.TOOL) {
        Column({ space: 6 }) {
          Row() {
            Text(`工具结果 · ${toolDisplayName(item.toolName)}`)
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(item.status === MessageStatus.ERROR ? UI_ERROR : UI_SUBTLE)
            Blank()
            Text(item.status === MessageStatus.ERROR ? '失败' : '完成')
              .fontSize(11)
              .fontColor(item.status === MessageStatus.ERROR ? UI_ERROR : UI_SUBTLE)
          }
          .width('100%')

          Text(item.content)
            .fontSize(13)
            .lineHeight(19)
            .fontColor(UI_TEXT)
            .width('100%')
        }
        .width('100%')
        .padding(12)
        .backgroundColor(item.status === MessageStatus.ERROR ? UI_ERROR_BG : UI_CARD)
        .borderRadius(12)
        .border({ width: 1, color: item.status === MessageStatus.ERROR ? UI_ERROR_BORDER : UI_BORDER })
      } else {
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
              .fontColor(UI_TEXT)
              .width('100%')
          }
          if (item.status === MessageStatus.INTERRUPTED) {
            Text('生成已中断')
              .fontSize(11)
              .fontColor(UI_SUBTLE)
              .width('100%')
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding(12)
        .backgroundColor(UI_CARD)
        .borderRadius(12)
        .border({ width: 1, color: UI_BORDER })
      }
    }
    .width('100%')
  }

  @Builder
  ToolCallChip(call: ToolCall) {
    Column({ space: 4 }) {
      Row({ space: 6 }) {
        Text('调用工具')
          .fontSize(11)
          .fontColor(UI_PRIMARY)
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          .backgroundColor(UI_CARD)
          .borderRadius(6)
        Text(toolDisplayName(call.name))
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(UI_PRIMARY)
      }
      .width('100%')

      Text(this.describeCall(call))
        .fontSize(12)
        .fontColor(UI_SUBTLE)
        .width('100%')
        .maxLines(4)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .padding(8)
    .backgroundColor(UI_PRIMARY_SOFT)
    .borderRadius(8)
  }

  @Builder
  StreamingItem() {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        LoadingProgress()
          .width(16)
          .height(16)
          .color(UI_PRIMARY)
        Text(this.controller.runningStatus.length > 0 ? this.controller.runningStatus : '思考中…')
          .fontSize(12)
          .fontColor(UI_SUBTLE)
      }
      .width('100%')

      if (this.controller.streamingText.length > 0) {
        Text(this.controller.streamingText)
          .fontSize(15)
          .lineHeight(22)
          .fontColor(UI_TEXT)
          .width('100%')
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(12)
    .backgroundColor(UI_CARD)
    .borderRadius(12)
    .border({ width: 1, color: UI_BORDER })
  }

  @Builder
  ErrorBanner() {
    Column() {
      Row({ space: 8 }) {
        Text(this.controller.errorText)
          .fontSize(13)
          .fontColor(UI_ERROR)
          .layoutWeight(1)
        Button('关闭')
          .fontSize(12)
          .height(28)
          .backgroundColor(Color.Transparent)
          .fontColor(UI_ERROR)
          .onClick(() => {
            this.controller.clearError();
          })
      }
      .width('100%')
      .padding(10)
      .backgroundColor(UI_ERROR_BG)
      .borderRadius(10)
      .border({ width: 1, color: UI_ERROR_BORDER })
    }
    .width('100%')
    .padding({ left: 12, right: 12, bottom: 8 })
  }

  @Builder
  ConfirmCard(call: ToolCall) {
    Column() {
      Column({ space: 8 }) {
        Text(`需要确认：${toolDisplayName(call.name)}`)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(UI_TEXT)
          .width('100%')
        Text(this.describeCall(call))
          .fontSize(12)
          .fontColor(UI_SUBTLE)
          .width('100%')
          .maxLines(5)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Row({ space: 10 }) {
          Button('拒绝')
            .layoutWeight(1)
            .height(38)
            .fontSize(14)
            .backgroundColor(UI_CARD)
            .fontColor(UI_SUBTLE)
            .border({ width: 1, color: UI_BORDER })
            .onClick(() => {
              this.controller.confirmPending(false);
            })
          Button('允许执行')
            .layoutWeight(1)
            .height(38)
            .fontSize(14)
            .backgroundColor(UI_PRIMARY)
            .fontColor('#FFFFFF')
            .onClick(() => {
              this.controller.confirmPending(true);
            })
        }
        .width('100%')
      }
      .width('100%')
      .padding(12)
      .backgroundColor(UI_CARD)
      .borderRadius(12)
      .border({ width: 1, color: UI_PRIMARY })
    }
    .width('100%')
    .padding({ left: 12, right: 12, bottom: 8 })
  }

  @Builder
  InputBar() {
    Row({ space: 8 }) {
      TextInput({
        text: this.inputText,
        placeholder: this.controller.hasActiveConfig() ? '描述你的任务，例如：明天早上 7 点叫我起床' : '请先在设置中配置模型'
      })
        .layoutWeight(1)
        .height(44)
        .backgroundColor(UI_CARD)
        .borderRadius(12)
        .border({ width: 1, color: UI_BORDER })
        .fontSize(15)
        .fontColor(UI_TEXT)
        .placeholderColor(UI_SUBTLE)
        .enterKeyType(EnterKeyType.Send)
        .enabled(!this.controller.running)
        .onChange((value: string) => {
          this.inputText = value;
        })
        .onSubmit(() => {
          this.onSendTap();
        })
      Button(this.controller.running ? '停止' : '发送')
        .height(44)
        .width(72)
        .fontSize(15)
        .backgroundColor(this.controller.running ? UI_DANGER : UI_PRIMARY)
        .fontColor('#FFFFFF')
        .enabled(this.controller.running ||
          (this.inputText.trim().length > 0 && this.controller.hasActiveConfig()))
        .opacity(this.controller.running ||
          (this.inputText.trim().length > 0 && this.controller.hasActiveConfig()) ? 1 : 0.4)
        .onClick(() => {
          this.onSendTap();
        })
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 8, bottom: 12 })
    .backgroundColor(UI_BG)
  }
}
