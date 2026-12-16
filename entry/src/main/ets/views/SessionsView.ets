import { errorMessage } from '../common/CancelToken';
import { formatDateTime } from '../common/TimeFormat';
import { Session } from '../domain/models/Session';
import { AgentController } from '../service/AgentController';
import { UI_BG, UI_BORDER, UI_CARD, UI_DANGER, UI_ERROR_BORDER, UI_PRIMARY, UI_PRIMARY_SOFT, UI_SUBTLE, UI_TEXT } from './UiTheme';

/**
 * 会话管理视图：新建、切换、重命名与删除会话。
 */
@ComponentV2
export struct SessionsView {
  @Require @Param controller: AgentController;
  @Local editingId: string = '';
  @Local editingTitle: string = '';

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
    this.editingId = session.id;
    this.editingTitle = session.title;
  }

  /**
   * 取消重命名。
   */
  private cancelRename(): void {
    this.editingId = '';
    this.editingTitle = '';
  }

  /**
   * 保存重命名。
   */
  private async saveRename(): Promise<void> {
    try {
      await this.controller.renameSession(this.editingId, this.editingTitle);
      this.editingId = '';
      this.editingTitle = '';
    } catch (err) {
      this.toast(errorMessage(err as Object));
    }
  }

  /**
   * 弹出删除确认框。
   * @param session 会话。
   */
  private async confirmDelete(session: Session): Promise<void> {
    try {
      const result = await this.getUIContext().getPromptAction().showDialog({
        title: '删除会话',
        message: `确定删除“${session.title}”及其全部消息吗？`,
        buttons: [
          { text: '取消', color: '#6B7280' },
          { text: '删除', color: '#DC2626' }
        ]
      });
      if (result.index === 1) {
        await this.doDelete(session.id);
      }
    } catch (err) {
    }
  }

  /**
   * 执行删除会话。
   * @param sessionId 会话 ID。
   */
  private async doDelete(sessionId: string): Promise<void> {
    try {
      await this.controller.deleteSession(sessionId);
    } catch (err) {
      this.toast(errorMessage(err as Object));
    }
  }

  build() {
    Column() {
      Row() {
        Column({ space: 2 }) {
          Text('会话')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(UI_TEXT)
          Text(`共 ${this.controller.sessions.length} 个会话`)
            .fontSize(12)
            .fontColor(UI_SUBTLE)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Button('新建会话')
          .height(36)
          .fontSize(14)
          .backgroundColor(UI_PRIMARY)
          .fontColor('#FFFFFF')
          .enabled(!this.controller.running)
          .onClick(() => {
            this.createSession();
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 14, bottom: 10 })

      List({ space: 10 }) {
        ForEach(this.controller.sessions, (session: Session) => {
          ListItem() {
            this.SessionItem(session)
          }
        }, (session: Session) => session.id)
      }
      .layoutWeight(1)
      .width('100%')
      .padding({ left: 12, right: 12, bottom: 12 })
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(UI_BG)
  }

  @Builder
  SessionItem(session: Session) {
    Column({ space: 8 }) {
      if (this.editingId === session.id) {
        Row({ space: 8 }) {
          TextInput({ text: this.editingTitle })
            .layoutWeight(1)
            .height(40)
            .backgroundColor(UI_CARD)
            .borderRadius(10)
            .border({ width: 1, color: UI_BORDER })
            .fontSize(14)
            .onChange((value: string) => {
              this.editingTitle = value;
            })
          Button('保存')
            .height(36)
            .fontSize(13)
            .backgroundColor(UI_PRIMARY)
            .fontColor('#FFFFFF')
            .onClick(() => {
              this.saveRename();
            })
          Button('取消')
            .height(36)
            .fontSize(13)
            .backgroundColor(UI_CARD)
            .fontColor(UI_SUBTLE)
            .border({ width: 1, color: UI_BORDER })
            .onClick(() => {
              this.cancelRename();
            })
        }
        .width('100%')
      } else {
        Row({ space: 8 }) {
          Column({ space: 4 }) {
            Row({ space: 6 }) {
              Text(session.title)
                .fontSize(15)
                .fontWeight(session.id === this.controller.activeSessionId ? FontWeight.Bold : FontWeight.Normal)
                .fontColor(UI_TEXT)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
              if (session.id === this.controller.activeSessionId) {
                Text('当前')
                  .fontSize(11)
                  .fontColor(UI_PRIMARY)
                  .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                  .backgroundColor(UI_PRIMARY_SOFT)
                  .borderRadius(6)
              }
            }
            .width('100%')

            Text(`最近更新：${formatDateTime(session.updatedAt)}`)
              .fontSize(12)
              .fontColor(UI_SUBTLE)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          .onClick(() => {
            this.switchTo(session.id);
          })

          Button('重命名')
            .height(32)
            .fontSize(12)
            .padding({ left: 8, right: 8 })
            .backgroundColor(UI_CARD)
            .fontColor(UI_SUBTLE)
            .border({ width: 1, color: UI_BORDER })
            .enabled(!this.controller.running)
            .onClick(() => {
              this.startRename(session);
            })
          Button('删除')
            .height(32)
            .fontSize(12)
            .padding({ left: 8, right: 8 })
            .backgroundColor(UI_CARD)
            .fontColor(UI_DANGER)
            .border({ width: 1, color: UI_ERROR_BORDER })
            .enabled(!this.controller.running)
            .onClick(() => {
              this.confirmDelete(session);
            })
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding(12)
    .backgroundColor(UI_CARD)
    .borderRadius(12)
    .border({
      width: 1,
      color: session.id === this.controller.activeSessionId ? UI_PRIMARY : UI_BORDER
    })
  }
}
