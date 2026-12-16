import { UI_RED } from './UiTheme';

export const MOTION_FAST: number = 140;
export const MOTION_NORMAL: number = 220;
export const MOTION_SLOW: number = 320;
export const MOTION_CURVE: Curve = Curve.FastOutSlowIn;

/**
 * 构造统一的动画参数。
 * @param duration 时长（毫秒）。
 * @returns 动画参数。
 */
export function motion(duration: number = MOTION_NORMAL): AnimateParam {
  const param: AnimateParam = { duration: duration, curve: MOTION_CURVE };
  return param;
}

/**
 * 标签切换时的横向滑入过渡。
 * @returns 过渡效果。
 */
export function tabTransition(): TransitionEffect {
  return TransitionEffect.OPACITY
    .combine(TransitionEffect.translate({ x: 16 }))
    .animation(motion(MOTION_NORMAL));
}

/**
 * 面板/弹层出现时的缩放过渡。
 * @returns 过渡效果。
 */
export function popTransition(): TransitionEffect {
  return TransitionEffect.OPACITY
    .combine(TransitionEffect.scale({ x: 0.94, y: 0.94 }))
    .animation(motion(MOTION_NORMAL));
}

/**
 * 纯透明度过渡。
 * @returns 过渡效果。
 */
export function fadeTransition(): TransitionEffect {
  return TransitionEffect.OPACITY.animation(motion(MOTION_NORMAL));
}

/**
 * 组件首次出现时的淡入上移容器。
 */
@ComponentV2
export struct MotionReveal {
  @BuilderParam content: () => void = this.emptyContent;
  @Param revealOffset: number = 12;
  @Local shown: boolean = false;

  @Builder
  emptyContent() {
  }

  build() {
    Column() {
      this.content()
    }
    .width('100%')
    .opacity(this.shown ? 1 : 0)
    .translate({ y: this.shown ? 0 : this.revealOffset })
    .animation(motion(MOTION_NORMAL))
    .onAppear(() => {
      this.shown = true;
    })
  }
}

/**
 * 统一的旋转朱红方块，用于运行中与加载状态。
 */
@ComponentV2
export struct RunningMark {
  @Param markSize: number = 10;
  @Local angle: number = 0;

  build() {
    Row()
      .width(this.markSize)
      .height(this.markSize)
      .backgroundColor(UI_RED)
      .rotate({ angle: this.angle })
      .animation({ duration: 1100, curve: Curve.Linear, iterations: -1 })
      .onAppear(() => {
        this.angle = 360;
      })
  }
}
