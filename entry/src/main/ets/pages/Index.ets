import { common } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { LAUNCH_TASK_EVENT, LaunchIntent } from '../common/LaunchIntent';
import { AgentController } from '../service/AgentController';
import { TaskController } from '../service/TaskController';
import { ChatView } from '../views/ChatView';
import { SessionsView } from '../views/SessionsView';
import { SettingsView } from '../views/SettingsView';
import { TasksView } from '../views/TasksView';
import { ProunEmblem } from '../views/ProunEmblem';
import { MOTION_FAST, MOTION_NORMAL, MOTION_SLOW, MotionReveal, motion, RunningMark, tabTransition } from '../views/Motion';
import { UI_INK, UI_INK_SOFT, UI_LINE_SOFT, UI_MUTED, UI_ON_INK, UI_PAPER, UI_PAPER_LIGHT, UI_RED } from '../views/UiTheme';

/**
 * 应用根页面：构成主义刊头 + 四视图切换（对话 / 委托 / 会话 / 设置）+ 几何导航栏。
 */
@Entry
@ComponentV2
struct Index {
  @Local controller: AgentController = new AgentController();
  @Local taskController: TaskController = new TaskController();
  @Local activeTab: number = 0;
  @Local pageShown: boolean = false;
  @Local pressedTab: number = -1;
  @Local statusBarHeight: number = 0;
  @Local navigationBarHeight: number = 0;
  private launchCallback: () => void = () => {
    this.handleLaunchEvent();
  };

  aboutToAppear(): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    context.eventHub.on(LAUNCH_TASK_EVENT, this.launchCallback);
    this.loadSystemBarInsets();
    this.initController();
  }

  aboutToDisappear(): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    context.eventHub.off(LAUNCH_TASK_EVENT, this.launchCallback);
  }

  onPageShow(): void {
    this.handlePageShow();
  }

  /**
   * 切换底部标签并触发内容转场。
   * @param index 目标标签下标。
   */
  private switchTab(index: number): void {
    if (index === this.activeTab) {
      return;
    }
    this.getUIContext().animateTo(motion(MOTION_NORMAL), () => {
      this.activeTab = index;
    });
  }

  /**
   * 获取宿主上下文并初始化控制器。
   */
  private async initController(): Promise<void> {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    await this.controller.init(context);
    if (!this.controller.ready) {
      return;
    }
    const services = this.controller.getServices();
    if (services !== null && !this.taskController.initialized) {
      await this.taskController.init(services, context);
    }
    this.handleLaunchEvent();
  }

  /**
   * 读取系统状态栏与导航栏占用高度，用于沉浸式布局避让。
   */
  private async loadSystemBarInsets(): Promise<void> {
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const mainWindow = await window.getLastWindow(context);
      const systemArea = mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      let topPx = systemArea.topRect.height;
      let bottomPx = systemArea.bottomRect.height;
      try {
        const indicatorArea = mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
        if (indicatorArea.visible && indicatorArea.bottomRect.height > bottomPx) {
          bottomPx = indicatorArea.bottomRect.height;
        }
      } catch (err) {
      }
      const uiContext = this.getUIContext();
      this.statusBarHeight = uiContext.px2vp(topPx);
      this.navigationBarHeight = uiContext.px2vp(bottomPx);
    } catch (err) {
    }
  }

  /**
   * 页面重新显示时补跑到期任务并处理启动参数。
   */
  private async handlePageShow(): Promise<void> {
    if (!this.controller.ready || !this.taskController.initialized) {
      return;
    }
    await this.taskController.handleForeground();
    this.handleLaunchEvent();
  }

  /**
   * 响应系统提醒/通知携带的任务 ID，切换到委托页并打开详情。
   */
  private handleLaunchEvent(): void {
    if (!this.controller.ready || !this.taskController.initialized) {
      return;
    }
    const taskId = LaunchIntent.consumeTaskId();
    if (taskId.length === 0) {
      return;
    }
    this.getUIContext().animateTo(motion(MOTION_NORMAL), () => {
      this.activeTab = 1;
    });
    this.taskController.openTask(taskId);
  }

  build() {
    Column() {
      this.Header()

      if (this.controller.initializing) {
        this.LoadingView()
      } else if (this.controller.initError.length > 0) {
        this.InitErrorView()
      } else {
        Column() {
          if (this.activeTab === 0) {
            Column() {
              ChatView({ controller: this.controller })
            }
            .width('100%')
            .height('100%')
            .transition(tabTransition())
          } else if (this.activeTab === 1) {
            Column() {
              TasksView({ controller: this.taskController })
            }
            .width('100%')
            .height('100%')
            .transition(tabTransition())
          } else if (this.activeTab === 2) {
            Column() {
              SessionsView({ controller: this.controller })
            }
            .width('100%')
            .height('100%')
            .transition(tabTransition())
          } else {
            Column() {
              SettingsView({ controller: this.controller })
            }
            .width('100%')
            .height('100%')
            .transition(tabTransition())
          }
        }
        .width('100%')
        .layoutWeight(1)
      }

      this.BottomBar()
    }
    .width('100%')
    .height('100%')
    .backgroundColor(UI_PAPER)
    .opacity(this.pageShown ? 1 : 0)
    .translate({ y: this.pageShown ? 0 : 12 })
    .animation(motion(MOTION_SLOW))
    .onAppear(() => {
      this.pageShown = true;
    })
  }

  @Builder
  Header() {
    Column() {
      Column() {
        Row() {
          Column({ space: 2 }) {
            Row({ space: 6 }) {
              Column()
                .width(8)
                .height(8)
                .backgroundColor(UI_RED)
              Text('ПРОУН / 1919')
                .fontSize(10)
                .letterSpacing(2)
                .fontColor(UI_ON_INK)
            }
            .alignItems(VerticalAlign.Center)

            Text('PROUN')
              .fontSize(34)
              .fontWeight(FontWeight.Bold)
              .letterSpacing(4)
              .fontColor(UI_ON_INK)
              .lineHeight(38)

            Text('确认新事物的计划智能体')
              .fontSize(12)
              .letterSpacing(1)
              .fontColor(UI_LINE_SOFT)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          ProunEmblem({ emblemSize: 68, onDark: true })
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)

        Row() {
          Text(this.tabCode())
            .fontSize(10)
            .letterSpacing(1.5)
            .fontColor(UI_ON_INK)
          Blank()
          Stack({ alignContent: Alignment.Center }) {
            Row({ space: 6 }) {
              if (this.controller.running) {
                RunningMark({ markSize: 9 })
              }
              Text('RUNNING / 运行中')
                .fontSize(10)
                .fontWeight(FontWeight.Bold)
                .letterSpacing(1.2)
                .fontColor(UI_ON_INK)
            }
            .alignItems(VerticalAlign.Center)
            .opacity(this.controller.running ? 1 : 0)
            .animation(motion(MOTION_NORMAL))

            Text('PLAN · ACT · VERIFY')
              .fontSize(9)
              .letterSpacing(1.5)
              .fontColor(UI_LINE_SOFT)
              .opacity(this.controller.running ? 0 : 1)
              .animation(motion(MOTION_NORMAL))
          }
          .height(16)
        }
        .width('100%')
        .margin({ top: 10 })
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 14 + this.statusBarHeight, bottom: 12 })
      .backgroundColor(UI_INK)

      Row()
        .width('100%')
        .height(4)
        .backgroundColor(UI_RED)
    }
    .width('100%')
  }

  /**
   * 当前标签对应的编号标题。
   * @returns 编号文本。
   */
  private tabCode(): string {
    if (this.activeTab === 0) {
      return '01 / 对话';
    }
    if (this.activeTab === 1) {
      return '02 / 委托';
    }
    if (this.activeTab === 2) {
      return '03 / 会话';
    }
    return '04 / 设置';
  }

  @Builder
  LoadingView() {
    Column({ space: 14 }) {
      ProunEmblem({ emblemSize: 104, onDark: false })
      Text('ПРОУН / PROUN')
        .fontSize(14)
        .fontWeight(FontWeight.Bold)
        .letterSpacing(2)
        .fontColor(UI_INK)
      Row({ space: 8 }) {
        RunningMark({ markSize: 10 })
        Text('正在初始化…')
          .fontSize(12)
          .letterSpacing(1)
          .fontColor(UI_MUTED)
      }
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  InitErrorView() {
    Column() {
      MotionReveal() {
        Column() {
          Row() {
            Column()
              .width(8)
              .height(8)
              .backgroundColor(UI_ON_INK)
            Text('ERROR / INIT FAILED')
              .fontSize(10)
              .fontWeight(FontWeight.Bold)
              .letterSpacing(1.5)
              .fontColor(UI_ON_INK)
          }
          .width('100%')
          .padding({ left: 12, right: 12, top: 9, bottom: 9 })
          .backgroundColor(UI_RED)
          .alignItems(VerticalAlign.Center)

          Column({ space: 12 }) {
            Text('初始化失败')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(UI_INK)
              .width('100%')
            Text(this.controller.initError)
              .fontSize(13)
              .lineHeight(19)
              .fontColor(UI_INK_SOFT)
              .width('100%')
            Button('重试')
              .type(ButtonType.Normal)
              .borderRadius(0)
              .height(42)
              .width('100%')
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .backgroundColor(UI_INK)
              .fontColor(UI_ON_INK)
              .border({ width: 2, color: UI_INK })
              .onClick(() => {
                this.initController();
              })
          }
          .width('100%')
          .padding(16)
          .alignItems(HorizontalAlign.Start)
        }
        .width('88%')
        .backgroundColor(UI_PAPER_LIGHT)
        .border({ width: 2, color: UI_INK })
        .shadow({ radius: 1, color: UI_RED, offsetX: 5, offsetY: 5 })
      }
    }
    .width('100%')
    .layoutWeight(1)
    .padding(24)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  TabButton(index: number, code: string, label: string) {
    Row({ space: 5 }) {
      Column()
        .width(5)
        .height(5)
        .backgroundColor(UI_RED)
        .opacity(this.activeTab === index ? 1 : 0)
        .scale({
          x: this.activeTab === index ? 1 : 0.4,
          y: this.activeTab === index ? 1 : 0.4
        })
        .animation(motion(MOTION_FAST))

      Text(code)
        .fontSize(9)
        .letterSpacing(1)
        .fontColor(this.activeTab === index ? UI_LINE_SOFT : UI_MUTED)
        .animation(motion(MOTION_FAST))
      Text(label)
        .fontSize(12)
        .fontWeight(FontWeight.Bold)
        .letterSpacing(1)
        .fontColor(this.activeTab === index ? UI_ON_INK : UI_INK)
        .animation(motion(MOTION_FAST))
    }
    .layoutWeight(1)
    .height(40)
    .justifyContent(FlexAlign.Center)
    .backgroundColor(this.activeTab === index ? UI_INK : UI_PAPER_LIGHT)
    .scale({
      x: this.pressedTab === index ? 0.96 : 1,
      y: this.pressedTab === index ? 0.96 : 1
    })
    .animation(motion(MOTION_FAST))
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.pressedTab = index;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressedTab = -1;
      }
    })
    .onClick(() => {
      this.pressedTab = -1;
      this.switchTab(index);
    })
  }

  @Builder
  BottomBar() {
    Column() {
      Divider()
        .strokeWidth(2)
        .color(UI_INK)
      Row() {
        this.TabButton(0, '01', '对话')
        this.TabButton(1, '02', '委托')
        this.TabButton(2, '03', '会话')
        this.TabButton(3, '04', '设置')
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({ bottom: this.navigationBarHeight })
    .backgroundColor(UI_PAPER_LIGHT)
  }
}
