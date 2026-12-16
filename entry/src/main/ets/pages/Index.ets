import { common } from '@kit.AbilityKit';
import { AgentController } from '../service/AgentController';
import { ChatView } from '../views/ChatView';
import { SessionsView } from '../views/SessionsView';
import { SettingsView } from '../views/SettingsView';
import { UI_BG, UI_BORDER, UI_CARD, UI_PRIMARY, UI_SUBTLE, UI_TEXT } from '../views/UiTheme';

/**
 * 应用根页面：顶部标题栏 + 三视图切换（对话 / 会话 / 设置）+ 底部导航。
 */
@Entry
@ComponentV2
struct Index {
  @Local controller: AgentController = new AgentController();
  @Local activeTab: number = 0;

  aboutToAppear(): void {
    this.initController();
  }

  /**
   * 获取宿主上下文并初始化控制器。
   */
  private initController(): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.controller.init(context);
  }

  build() {
    Column() {
      this.Header()

      if (this.controller.initializing) {
        Column({ space: 12 }) {
          LoadingProgress()
            .width(36)
            .height(36)
            .color(UI_PRIMARY)
          Text('正在初始化…')
            .fontSize(14)
            .fontColor(UI_SUBTLE)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else if (this.controller.initError.length > 0) {
        Column({ space: 12 }) {
          Text('初始化失败')
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(UI_TEXT)
          Text(this.controller.initError)
            .fontSize(13)
            .fontColor(UI_SUBTLE)
            .textAlign(TextAlign.Center)
          Button('重试')
            .height(38)
            .fontSize(14)
            .backgroundColor(UI_PRIMARY)
            .fontColor('#FFFFFF')
            .onClick(() => {
              this.initController();
            })
        }
        .width('100%')
        .layoutWeight(1)
        .padding(24)
        .justifyContent(FlexAlign.Center)
      } else {
        Column() {
          if (this.activeTab === 0) {
            ChatView({ controller: this.controller })
          } else if (this.activeTab === 1) {
            SessionsView({ controller: this.controller })
          } else {
            SettingsView({ controller: this.controller })
          }
        }
        .width('100%')
        .layoutWeight(1)
      }

      this.BottomBar()
    }
    .width('100%')
    .height('100%')
    .backgroundColor(UI_BG)
  }

  @Builder
  Header() {
    Column() {
      Row() {
        Column({ space: 2 }) {
          Text(this.activeTab === 0 ? 'Proun' : (this.activeTab === 1 ? '会话管理' : '模型设置'))
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor(UI_TEXT)
          if (this.activeTab === 0) {
            Text(this.controller.getActiveConfigLabel())
              .fontSize(12)
              .fontColor(UI_SUBTLE)
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        if (this.controller.running) {
          Row({ space: 6 }) {
            LoadingProgress()
              .width(14)
              .height(14)
              .color(UI_PRIMARY)
            Text('运行中')
              .fontSize(12)
              .fontColor(UI_PRIMARY)
          }
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 14, bottom: 10 })

      Divider()
        .strokeWidth(1)
        .color(UI_BORDER)
    }
    .width('100%')
    .backgroundColor(UI_CARD)
  }

  @Builder
  TabButton(index: number, label: string) {
    Button(label)
      .layoutWeight(1)
      .height(38)
      .fontSize(13)
      .backgroundColor(this.activeTab === index ? '#EEF3FF' : Color.Transparent)
      .fontColor(this.activeTab === index ? UI_PRIMARY : UI_SUBTLE)
      .onClick(() => {
        this.activeTab = index;
      })
  }

  @Builder
  BottomBar() {
    Column() {
      Divider()
        .strokeWidth(1)
        .color(UI_BORDER)
      Row({ space: 6 }) {
        this.TabButton(0, '对话')
        this.TabButton(1, '会话')
        this.TabButton(2, '设置')
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 8, bottom: 10 })
    }
    .width('100%')
    .backgroundColor(UI_CARD)
  }
}
