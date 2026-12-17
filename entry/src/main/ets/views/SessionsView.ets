import { errorMessage } from '../common/CancelToken';
import { formatDateTime } from '../common/TimeFormat';
import { Session } from '../domain/models/Session';
import { AgentController } from '../service/AgentController';
import { fadeTransition, MOTION_FAST, MOTION_NORMAL, MotionReveal, motion, popTransition } from './Motion';
import { formatIndex, UI_INK, UI_MUTED, UI_ON_INK, UI_PAPER, UI_PAPER_LIGHT, UI_RED } from './UiTheme';

/**
 * 会话管理视图：构成主义编号档案列表，支持新建、切换、重命名与删除。
 */
@ComponentV2
export struct SessionsView {
  @Require @Param controller: AgentController;
  @Local editingId: string = '';
  @Local editingTitle: string = '';
  @Local pendingDeleteId: string = '';
  @Local pendingDeleteTitle: string = '';
  @Local shown: boolean = false;
  @Local pressedSessionId: string = '';

  /**
   * 显示短提示。
   * @param message 提示文本。
   */
  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2200 });
  }

  /**
   * 新建会话。
   */
  private async createSession(): Promise<void> {
    try {
      await this.controller.createSession();
      this.toast('已新建会话');
    } catch (err) {
      this.toast(errorMessage(err as Object));
    }
  }

  /**
   * 切换到指定会话。
   * @param sessionId 会话 ID。
   */
  private async switchTo(sessionId: string): Promise<void> {
    try {
      await this.controller.switchSession(sessionId);
    } catch (err) {
      this.toast(errorMessage(err as Object));
    }
  }

  /**
   * 进入行内重命名状态。
   * @param session 会话。
   */
  private startRename(session: Session): void {
    this.getUIContext().animateTo(motion(MOTION_NORMAL), () => {
      this.editingId = session.id;
      this.editingTitle = session.title;
    });
  }

  /**
   * 取消重命名。
   */
  private cancelRename(): void {
    this.getUIContext().animateTo(motion(MOTION_FAST), () => {
      this.editingId = '';
      this.editingTitle = '';
    });
  }

  /**
   * 保存重命名。
   */
  private async saveRename(): Promise<void> {
    try {
      await this.controller.renameSession(this.editingId, this.editingTitle);
      this.getUIContext().animateTo(motion(MOTION_FAST), () => {
        this.editingId = '';
        this.editingTitle = '';
      });
    } catch (err) {
      this.toast(errorMessage(err as Object));
    }
  }

  /**
   * 打开删除确认面板。
   * @param session 会话。
   */
  private askDelete(session: Session): void {
    this.getUIContext().animateTo(motion(MOTION_NORMAL), () => {
      this.pendingDeleteId = session.id;
      this.pendingDeleteTitle = session.title;
    });
  }

  /**
   * 关闭删除确认面板。
   */
  private cancelDelete(): void {
    this.getUIContext().animateTo(motion(MOTION_FAST), () => {
      this.pendingDeleteId = '';
      this.pendingDeleteTitle = '';
    });
  }

  /**
   * 确认删除会话。
   */
  private async confirmDelete(): Promise<void> {
    const sessionId = this.pendingDeleteId;
    if (sessionId.length === 0) {
      return;
    }
    this.cancelDelete();
    try {
      await this.controller.deleteSession(sessionId);
    } catch (err) {
      this.toast(errorMessage(err as Object));
    }
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column() {
        Row({ space: 12 }) {
          Text('03')
            .fontSize(42)
            .fontWeight(FontWeight.Bold)
            .fontColor(UI_RED)
            .lineHeight(44)

          Column({ space: 2 }) {
            Text('会话管理')
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor(UI_INK)
            Text('SESSIONS / LOCAL ARCHIVE')
              .fontSize(9)
              .letterSpacing(1.3)
              .fontColor(UI_MUTED)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          Button('+ 新建')
            .type(ButtonType.Normal)
            .borderRadius(0)
            .height(40)
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor(UI_ON_INK)
            .backgroundColor(UI_INK)
            .border({ width: 2, color: UI_INK })
            .shadow({ radius: 1, color: UI_RED, offsetX: 3, offsetY: 3 })
            .enabled(!this.controller.running)
            .opacity(this.controller.running ? 0.4 : 1)
            .animation(motion(MOTION_FAST))
            .onClick(() => {
              this.createSession();
            })
        }
        .width('100%')
        .padding({ left: 14, right: 18, top: 14, bottom: 12 })
        .alignItems(VerticalAlign.Center)

        Divider()
          .strokeWidth(2)
          .color(UI_INK)

        List({ space: 12 }) {
          ForEach(this.controller.sessions, (session: Session, index: number) => {
            ListItem() {
              MotionReveal() {
                this.SessionItem(session, index)
              }
            }
          }, (session: Session) => session.id)
        }
        .layoutWeight(1)
        .width('100%')
        .padding({ left: 12, right: 12, top: 12, bottom: 18 })
        .scrollBar(BarState.Off)
      }
      .width('100%')
      .height('100%')

      if (this.pendingDeleteId.length > 0) {
        this.DeleteOverlay()
      }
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
  SessionItem(session: Session, index: number) {
    Column() {
      Column({ space: 10 }) {
        if (this.editingId === session.id) {
          Column({ space: 10 }) {
            Row({ space: 6 }) {
              Column()
                .width(8)
                .height(8)
                .backgroundColor(UI_RED)
              Text('RENAME / 重命名')
                .fontSize(10)
                .fontWeight(FontWeight.Bold)
                .letterSpacing(1.2)
                .fontColor(UI_INK)
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            Row({ space: 8 }) {
              TextInput({ text: this.editingTitle })
                .layoutWeight(1)
                .height(42)
                .backgroundColor(UI_PAPER)
                .borderRadius(0)
                .border({ width: 2, color: UI_INK })
                .fontSize(14)
                .fontColor(UI_INK)
                .onChange((value: string) => {
                  this.editingTitle = value;
                })
              Button('保存')
                .type(ButtonType.Normal)
                .borderRadius(0)
                .height(42)
                .fontSize(12)
                .fontWeight(FontWeight.Bold)
                .backgroundColor(UI_INK)
                .fontColor(UI_ON_INK)
                .border({ width: 2, color: UI_INK })
                .onClick(() => {
                  this.saveRename();
                })
              Button('取消')
                .type(ButtonType.Normal)
                .borderRadius(0)
                .height(42)
                .fontSize(12)
                .fontColor(UI_INK)
                .backgroundColor(UI_PAPER_LIGHT)
                .border({ width: 2, color: UI_INK })
                .onClick(() => {
                  this.cancelRename();
                })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
          }
          .width('100%')
          .transition(popTransition())
        } else {
          Column({ space: 10 }) {
            Row({ space: 10 }) {
              Column() {
                Text(formatIndex(index + 1))
                  .fontSize(13)
                  .fontWeight(FontWeight.Bold)
                  .letterSpacing(1)
                  .fontColor(session.id === this.controller.activeSessionId ? UI_ON_INK : UI_INK)
                  .animation(motion(MOTION_FAST))
              }
              .width(42)
              .height(42)
              .justifyContent(FlexAlign.Center)
              .backgroundColor(session.id === this.controller.activeSessionId ? UI_INK : UI_PAPER)
              .border({ width: 2, color: UI_INK })
              .animation(motion(MOTION_FAST))

              Column({ space: 4 }) {
                Row({ space: 6 }) {
                  Text(session.title)
                    .fontSize(15)
                    .fontWeight(session.id === this.controller.activeSessionId ? FontWeight.Bold : FontWeight.Medium)
                    .fontColor(UI_INK)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .layoutWeight(1)
                  if (session.id === this.controller.activeSessionId) {
                    Text('当前')
                      .fontSize(10)
                      .fontWeight(FontWeight.Bold)
                      .letterSpacing(1)
                      .fontColor(UI_ON_INK)
                      .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                      .backgroundColor(UI_RED)
                  }
                }
                .width('100%')
                .alignItems(VerticalAlign.Center)

                Text(`更新 ${formatDateTime(session.updatedAt)}`)
                  .fontSize(11)
                  .letterSpacing(0.5)
                  .fontColor(UI_MUTED)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              .scale({
                x: this.pressedSessionId === session.id ? 0.98 : 1,
                y: this.pressedSessionId === session.id ? 0.98 : 1
              })
              .animation(motion(MOTION_FAST))
              .onTouch((event: TouchEvent) => {
                if (event.type === TouchType.Down) {
                  this.pressedSessionId = session.id;
                } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
                  this.pressedSessionId = '';
                }
              })
              .onClick(() => {
                this.pressedSessionId = '';
                this.switchTo(session.id);
              })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            Row({ space: 8 }) {
              Blank()
              Button('重命名')
                .type(ButtonType.Normal)
                .borderRadius(0)
                .height(30)
                .padding({ left: 10, right: 10 })
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(UI_INK)
                .backgroundColor(UI_PAPER_LIGHT)
                .border({ width: 1, color: UI_INK })
                .enabled(!this.controller.running)
                .opacity(this.controller.running ? 0.4 : 1)
                .animation(motion(MOTION_FAST))
                .onClick(() => {
                  this.startRename(session);
                })
              Button('删除')
                .type(ButtonType.Normal)
                .borderRadius(0)
                .height(30)
                .padding({ left: 10, right: 10 })
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(UI_RED)
                .backgroundColor(UI_PAPER_LIGHT)
                .border({ width: 1, color: UI_RED })
                .enabled(!this.controller.running)
                .opacity(this.controller.running ? 0.4 : 1)
                .animation(motion(MOTION_FAST))
                .onClick(() => {
                  this.askDelete(session);
                })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
          }
          .width('100%')
          .transition(fadeTransition())
        }
      }
      .width('100%')
      .padding(12)
      .backgroundColor(UI_PAPER_LIGHT)
      .border({ width: 2, color: UI_INK })
      .shadow({
        radius: 1,
        color: session.id === this.controller.activeSessionId ? UI_RED : UI_INK,
        offsetX: 4,
        offsetY: 4
      })
      .animation(motion(MOTION_NORMAL))
    }
    .width('100%')
    .padding({ right: 4, bottom: 4 })
  }

  @Builder
  DeleteOverlay() {
    Column() {
      Column() {
        Row({ space: 8 }) {
          Column()
            .width(8)
            .height(8)
            .backgroundColor(UI_RED)
          Text('CONFIRM / 删除会话')
            .fontSize(10)
            .fontWeight(FontWeight.Bold)
            .letterSpacing(1.5)
            .fontColor(UI_ON_INK)
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 9, bottom: 9 })
        .backgroundColor(UI_INK)
        .alignItems(VerticalAlign.Center)

        Column({ space: 12 }) {
          Text(`确定删除“${this.pendingDeleteTitle}”及其全部消息吗？`)
            .fontSize(14)
            .lineHeight(21)
            .fontColor(UI_INK)
            .width('100%')

          Row({ space: 10 }) {
            Button('取消')
              .type(ButtonType.Normal)
              .borderRadius(0)
              .layoutWeight(1)
              .height(42)
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .backgroundColor(UI_PAPER_LIGHT)
              .fontColor(UI_INK)
              .border({ width: 2, color: UI_INK })
              .onClick(() => {
                this.cancelDelete();
              })
            Button('删除')
              .type(ButtonType.Normal)
              .borderRadius(0)
              .layoutWeight(1)
              .height(42)
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .backgroundColor(UI_RED)
              .fontColor(UI_ON_INK)
              .border({ width: 2, color: UI_INK })
              .onClick(() => {
                this.confirmDelete();
              })
          }
          .width('100%')
        }
        .width('100%')
        .padding(14)
      }
      .width('86%')
      .backgroundColor(UI_PAPER_LIGHT)
      .border({ width: 2, color: UI_INK })
      .shadow({ radius: 1, color: UI_RED, offsetX: 5, offsetY: 5 })
      .transition(popTransition())
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#B8171717')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .transition(fadeTransition())
    .onClick(() => {
    })
  }
}
