import { UI_INK, UI_ON_INK, UI_RED } from './UiTheme';

/**
 * 构成主义几何徽记：斜向重梁、红色体块与线框平面形成不对称张力。
 */
@ComponentV2
export struct ProunEmblem {
  @Param emblemSize: number = 64;
  @Param onDark: boolean = true;

  private strokeColor(): string {
    return this.onDark ? UI_ON_INK : UI_INK;
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width(this.emblemSize * 0.34)
        .height(this.emblemSize * 0.34)
        .border({ width: 2, color: this.strokeColor() })
        .translate({ x: this.emblemSize * 0.30, y: -this.emblemSize * 0.25 })

      Column()
        .width(2)
        .height(this.emblemSize * 0.70)
        .backgroundColor(this.strokeColor())
        .translate({ x: -this.emblemSize * 0.36, y: -this.emblemSize * 0.02 })

      Row()
        .width(this.emblemSize * 1.24)
        .height(this.emblemSize * 0.15)
        .backgroundColor(this.strokeColor())
        .rotate({ angle: -32 })

      Column()
        .width(this.emblemSize * 0.30)
        .height(this.emblemSize * 0.30)
        .backgroundColor(UI_RED)
        .translate({ x: -this.emblemSize * 0.22, y: this.emblemSize * 0.27 })

      Column()
        .width(6)
        .height(6)
        .backgroundColor(UI_RED)
        .translate({ x: this.emblemSize * 0.34, y: this.emblemSize * 0.32 })
    }
    .width(this.emblemSize)
    .height(this.emblemSize)
  }
}
