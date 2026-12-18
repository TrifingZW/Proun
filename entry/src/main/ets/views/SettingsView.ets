import { errorMessage } from '../common/CancelToken';
import { ModelConfig } from '../domain/models/ModelConfig';
import { SEARCH_PROVIDER_BRAVE, SEARCH_PROVIDER_TAVILY } from '../infra/web/SearchConfigStore';
import { AgentController } from '../service/AgentController';
import { fadeTransition, MOTION_FAST, MOTION_NORMAL, MotionReveal, motion, popTransition } from './Motion';
import { ProunEmblem } from './ProunEmblem';
import { UI_INK, UI_INK_SOFT, UI_LINE_SOFT, UI_MUTED, UI_ON_INK, UI_PAPER, UI_PAPER_LIGHT, UI_RED } from './UiTheme';

/**
 * 模型配置视图：构成主义表单与控制块，支持增删改、设为当前与连接测试。
 */
@ComponentV2
export struct SettingsView {
  @Require @Param controller: AgentController;
  @Local formVisible: boolean = false;
  @Local editingId: string = '';
  @Local nameInput: string = '';
  @Local baseUrlInput: string = 'https://api.openai.com/v1';
  @Local apiKeyInput: string = '';
  @Local modelInput: string = '';
  @Local temperatureInput: string = '0.7';
  @Local maxTokensInput: string = '2048';
  @Local streamEnabled: boolean = true;
  @Local testing: boolean = false;
  @Local saving: boolean = false;
  @Local pendingDeleteId: string = '';
  @Local pendingDeleteTitle: string = '';
  @Local shown: boolean = false;
  @Local streamPressed: boolean = false;
  @Local searchProvider: string = '';
  @Local searchApiKeyInput: string = '';
  @Local searchSaving: boolean = false;
  @Local searchTesting: boolean = false;

  aboutToAppear(): void {
    this.loadSearchSettings();
  }

  /**
   * 读取已保存的搜索服务提供者。
   */
  private async loadSearchSettings(): Promise<void> {
    try {
      this.searchProvider = await this.controller.getSearchProvider();
    } catch (err) {
    }
  }

  /**
   * 保存搜索服务配置。
   */
  private async saveSearchSettings(): Promise<void> {
    if (this.searchSaving) {
      return;
    }
    this.searchSaving = true;
    try {
      await this.controller.saveSearchConfig(this.searchProvider, this.searchApiKeyInput);
      this.searchApiKeyInput = '';
      this.toast('搜索源配置已保存');
    } catch (err) {
      this.toast(errorMessage(err as Object));
    } finally {
      this.searchSaving = false;
    }
  }

  /**
   * 测试搜索服务连通性。
   */
  private async testSearchSettings(): Promise<void> {
    if (this.searchTesting) {
      return;
    }
    if (this.searchProvider.length === 0) {
      this.toast('请先选择搜索服务');
      return;
    }
    this.searchTesting = true;
    try {
      const reply = await this.controller.testSearchConfig(this.searchProvider, this.searchApiKeyInput);
      this.toast(reply);
    } catch (err) {
      this.toast(`搜索测试失败：${errorMessage(err as Object)}`);
    } finally {
      this.searchTesting = false;
    }
  }

  /**
   * 显示短提示。
   * @param message 提示文本。
   */
  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2500 });
  }

  /**
   * 打开新增配置表单。
   */
  private startNew(): void {
    this.getUIContext().animateTo(motion(MOTION_NORMAL), () => {
      this.editingId = '';
      this.nameInput = '';
      this.baseUrlInput = 'https://api.openai.com/v1';
      this.apiKeyInput = '';
      this.modelInput = '';
      this.temperatureInput = '0.7';
      this.maxTokensInput = '2048';
      this.streamEnabled = true;
      this.formVisible = true;
    });
  }

  /**
   * 打开编辑配置表单，API Key 留空表示保持原密钥。
   * @param config 已有配置。
   */
  private startEdit(config: ModelConfig): void {
    this.getUIContext().animateTo(motion(MOTION_NORMAL), () => {
      this.editingId = config.id;
      this.nameInput = config.name;
      this.baseUrlInput = config.baseUrl;
      this.apiKeyInput = '';
      this.modelInput = config.model;
      this.temperatureInput = `${config.temperature}`;
      this.maxTokensInput = `${config.maxTokens}`;
      this.streamEnabled = config.streamEnabled;
      this.formVisible = true;
    });
  }

  /**
   * 关闭并重置表单。
   */
  private closeForm(): void {
    this.getUIContext().animateTo(motion(MOTION_FAST), () => {
      this.formVisible = false;
      this.editingId = '';
      this.apiKeyInput = '';
    });
  }

  /**
   * 将表单字段转换为配置草稿。
   * @returns 配置草稿。
   */
  private buildDraft(): ModelConfig {
    const temperatureText = this.temperatureInput.trim();
    const maxTokensText = this.maxTokensInput.trim();
    if (temperatureText.length === 0) {
      throw new Error('温度不能为空');
    }
    if (maxTokensText.length === 0) {
      throw new Error('最大输出 Token 不能为空');
    }
    const temperature = Number(temperatureText);
    const maxTokens = Number(maxTokensText);
    if (Number.isNaN(temperature)) {
      throw new Error('温度必须是数字');
    }
    if (Number.isNaN(maxTokens)) {
      throw new Error('最大输出 Token 必须是数字');
    }
    return new ModelConfig(this.editingId, this.nameInput, this.baseUrlInput, this.modelInput, temperature,
      maxTokens, this.streamEnabled);
  }

  /**
   * 保存当前表单。
   */
  private async save(): Promise<void> {
    if (this.saving) {
      return;
    }
    this.saving = true;
    try {
      const draft = this.buildDraft();
      await this.controller.saveConfig(draft, this.apiKeyInput);
      this.closeForm();
      this.toast('配置已保存');
    } catch (err) {
      this.toast(errorMessage(err as Object));
    } finally {
      this.saving = false;
    }
  }

  /**
   * 使用当前表单内容测试连接。
   */
  private async test(): Promise<void> {
    if (this.testing) {
      return;
    }
    this.testing = true;
    this.toast('正在测试连接…');
    try {
      const draft = this.buildDraft();
      const reply = await this.controller.testConnectionDraft(draft, this.apiKeyInput);
      const summary = reply.length > 60 ? `${reply.substring(0, 60)}…` : reply;
      this.toast(`连接成功：${summary}`);
    } catch (err) {
      this.toast(`连接失败：${errorMessage(err as Object)}`);
    } finally {
      this.testing = false;
    }
  }

  /**
   * 将配置设为当前模型。
   * @param configId 配置 ID。
   */
  private async activate(configId: string): Promise<void> {
    try {
      await this.controller.setActiveConfig(configId);
      this.toast('已设为当前模型');
    } catch (err) {
      this.toast(errorMessage(err as Object));
    }
  }

  /**
   * 打开删除配置确认面板。
   * @param config 配置。
   */
  private askDelete(config: ModelConfig): void {
    this.getUIContext().animateTo(motion(MOTION_NORMAL), () => {
      this.pendingDeleteId = config.id;
      this.pendingDeleteTitle = config.name;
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
   * 确认删除配置。
   */
  private async confirmDelete(): Promise<void> {
    const configId = this.pendingDeleteId;
    if (configId.length === 0) {
      return;
    }
    this.cancelDelete();
    try {
      await this.controller.deleteConfig(configId);
      if (this.editingId === configId) {
        this.closeForm();
      }
      this.toast('配置已删除');
    } catch (err) {
      this.toast(errorMessage(err as Object));
    }
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Scroll() {
        Column({ space: 14 }) {
          Row({ space: 12 }) {
            Text('04')
              .fontSize(42)
              .fontWeight(FontWeight.Bold)
              .fontColor(UI_RED)
              .lineHeight(44)

            Column({ space: 2 }) {
              Text('模型配置')
                .fontSize(20)
                .fontWeight(FontWeight.Bold)
                .fontColor(UI_INK)
              Text('MODELS / OPENAI COMPATIBLE')
                .fontSize(9)
                .letterSpacing(1.3)
                .fontColor(UI_MUTED)
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)

            Button('+ 新增')
              .type(ButtonType.Normal)
              .borderRadius(0)
              .height(40)
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor(UI_ON_INK)
              .backgroundColor(UI_INK)
              .border({ width: 2, color: UI_INK })
              .shadow({ radius: 1, color: UI_RED, offsetX: 3, offsetY: 3 })
              .onClick(() => {
                this.startNew();
              })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Divider()
            .strokeWidth(2)
            .color(UI_INK)

          if (this.controller.configs.length === 0 && !this.formVisible) {
            MotionReveal() {
              this.EmptyConfigs()
            }
          }

          ForEach(this.controller.configs, (config: ModelConfig) => {
            MotionReveal() {
              this.ConfigCard(config)
            }
          }, (config: ModelConfig) => this.configCardKey(config))

          if (this.formVisible) {
            this.ConfigForm()
          }

          this.SearchCard()

          Row({ space: 8 }) {
            Column()
              .width(8)
              .height(8)
              .backgroundColor(UI_RED)
            Text('工具调用需要模型支持 OpenAI function calling（tools）协议。')
              .fontSize(11)
              .lineHeight(16)
              .fontColor(UI_MUTED)
              .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
        }
        .width('100%')
        .padding({ left: 14, right: 18, top: 14, bottom: 24 })
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
      .backgroundColor(UI_PAPER)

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
  EmptyConfigs() {
    Column() {
      Column({ space: 12 }) {
        ProunEmblem({ emblemSize: 72, onDark: false })
        Text('尚无模型配置')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(UI_INK)
        Text('点击右上角“+ 新增”，填写 Base URL、模型名称与 API Key 即可开始。')
          .fontSize(12)
          .lineHeight(18)
          .fontColor(UI_MUTED)
          .textAlign(TextAlign.Center)
      }
      .width('100%')
      .padding({ top: 22, bottom: 22, left: 16, right: 16 })
      .backgroundColor(UI_PAPER_LIGHT)
      .border({ width: 2, color: UI_INK })
      .shadow({ radius: 1, color: UI_INK, offsetX: 4, offsetY: 4 })
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .padding({ right: 4, bottom: 4 })
  }

  /**
   * 生成模型配置卡片的渲染键，包含可编辑字段以便保存后刷新卡片。
   * @param config 模型配置。
   * @returns 渲染键。
   */
  private configCardKey(config: ModelConfig): string {
    return `${config.id}_${config.name}_${config.baseUrl}_${config.model}_${config.temperature}_` +
      `${config.maxTokens}_${config.streamEnabled ? '1' : '0'}`;
  }

  @Builder
  ConfigCard(config: ModelConfig) {
    Column() {
      Column() {
        Row() {
          Column({ space: 4 }) {
            Row({ space: 6 }) {
              Column()
                .width(8)
                .height(8)
                .backgroundColor(config.id === this.controller.activeConfigId ? UI_RED : UI_INK)
                .animation(motion(MOTION_FAST))
              Text(config.name)
                .fontSize(16)
                .fontWeight(FontWeight.Bold)
                .fontColor(UI_INK)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            Text(config.model)
              .fontSize(11)
              .letterSpacing(0.8)
              .fontColor(UI_MUTED)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          if (config.id === this.controller.activeConfigId) {
            Text('ACTIVE')
              .fontSize(9)
              .fontWeight(FontWeight.Bold)
              .letterSpacing(1.2)
              .fontColor(UI_ON_INK)
              .padding({ left: 6, right: 6, top: 3, bottom: 3 })
              .backgroundColor(UI_RED)
          }
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 10, bottom: 10 })
        .alignItems(VerticalAlign.Center)

        Divider()
          .strokeWidth(1)
          .color(UI_INK)

        Column({ space: 6 }) {
          Row({ space: 8 }) {
            Text('BASE URL')
              .fontSize(9)
              .letterSpacing(1)
              .fontColor(UI_MUTED)
              .width(66)
            Text(config.baseUrl)
              .fontSize(11)
              .fontColor(UI_INK_SOFT)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Row({ space: 8 }) {
            Text('PARAMS')
              .fontSize(9)
              .letterSpacing(1)
              .fontColor(UI_MUTED)
              .width(66)
            Text(`T ${config.temperature} / MAX ${config.maxTokens} / ${config.streamEnabled ? 'STREAM' : 'SYNC'}`)
              .fontSize(11)
              .fontColor(UI_INK_SOFT)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .padding(12)

        Divider()
          .strokeWidth(1)
          .color(UI_LINE_SOFT)

        Row({ space: 8 }) {
          if (config.id !== this.controller.activeConfigId) {
            Button('设为当前')
              .type(ButtonType.Normal)
              .borderRadius(0)
              .height(32)
              .padding({ left: 10, right: 10 })
              .fontSize(11)
              .fontWeight(FontWeight.Bold)
              .fontColor(UI_ON_INK)
              .backgroundColor(UI_INK)
              .border({ width: 1, color: UI_INK })
              .onClick(() => {
                this.activate(config.id);
              })
          }
          Blank()
          Button('编辑')
            .type(ButtonType.Normal)
            .borderRadius(0)
            .height(32)
            .padding({ left: 10, right: 10 })
            .fontSize(11)
            .fontColor(UI_INK)
            .backgroundColor(UI_PAPER_LIGHT)
            .border({ width: 1, color: UI_INK })
            .onClick(() => {
              this.startEdit(config);
            })
          Button('删除')
            .type(ButtonType.Normal)
            .borderRadius(0)
            .height(32)
            .padding({ left: 10, right: 10 })
            .fontSize(11)
            .fontColor(UI_RED)
            .backgroundColor(UI_PAPER_LIGHT)
            .border({ width: 1, color: UI_RED })
            .onClick(() => {
              this.askDelete(config);
            })
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 8, bottom: 10 })
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .backgroundColor(UI_PAPER_LIGHT)
      .border({ width: 2, color: UI_INK })
      .shadow({
        radius: 1,
        color: config.id === this.controller.activeConfigId ? UI_RED : UI_INK,
        offsetX: 4,
        offsetY: 4
      })
      .animation(motion(MOTION_NORMAL))
    }
    .width('100%')
    .padding({ right: 4, bottom: 4 })
  }

  @Builder
  ProviderButton(value: string, label: string) {
    Button(label)
      .type(ButtonType.Normal)
      .borderRadius(0)
      .layoutWeight(1)
      .height(34)
      .padding({ left: 2, right: 2 })
      .fontSize(11)
      .fontWeight(FontWeight.Bold)
      .backgroundColor(this.searchProvider === value ? UI_INK : UI_PAPER_LIGHT)
      .fontColor(this.searchProvider === value ? UI_ON_INK : UI_INK)
      .border({ width: 1, color: UI_INK })
      .onClick(() => {
        this.searchProvider = value;
      })
  }

  @Builder
  SearchCard() {
    Column() {
      Column({ space: 10 }) {
        Row({ space: 8 }) {
          Column()
            .width(8)
            .height(8)
            .backgroundColor(UI_RED)
          Text('SEARCH / 关注搜索源')
            .fontSize(10)
            .fontWeight(FontWeight.Bold)
            .letterSpacing(1.3)
            .fontColor(UI_INK)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Text('用于“每天关注某领域”任务按主题搜索；未配置时自动使用内置 AI 新闻与 Bing 搜索，也可只使用 Feed 地址。')
          .fontSize(11)
          .lineHeight(16)
          .fontColor(UI_MUTED)
          .width('100%')

        Row({ space: 6 }) {
          this.ProviderButton('', '不使用')
          this.ProviderButton(SEARCH_PROVIDER_TAVILY, 'Tavily')
          this.ProviderButton(SEARCH_PROVIDER_BRAVE, 'Brave')
        }
        .width('100%')

        Column({ space: 4 }) {
          this.FormLabel('搜索 API Key')
          TextInput({
            text: this.searchApiKeyInput,
            placeholder: this.searchProvider.length > 0 ? '留空则保留已保存的密钥' : '选择搜索服务后填写 API Key'
          })
            .type(InputType.Password)
            .width('100%')
            .height(42)
            .backgroundColor(UI_PAPER)
            .borderRadius(0)
            .border({ width: 2, color: UI_INK })
            .fontSize(14)
            .fontColor(UI_INK)
            .placeholderColor(UI_MUTED)
            .onChange((value: string) => {
              this.searchApiKeyInput = value;
            })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        Row({ space: 8 }) {
          Button(this.searchTesting ? '测试中…' : '测试连接')
            .type(ButtonType.Normal)
            .borderRadius(0)
            .layoutWeight(1)
            .height(40)
            .padding({ left: 4, right: 4 })
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .backgroundColor(UI_PAPER_LIGHT)
            .fontColor(UI_INK)
            .border({ width: 2, color: UI_INK })
            .enabled(!this.searchTesting && !this.searchSaving && this.searchProvider.length > 0)
            .opacity(!this.searchTesting && !this.searchSaving && this.searchProvider.length > 0 ? 1 : 0.4)
            .animation(motion(MOTION_FAST))
            .onClick(() => {
              this.testSearchSettings();
            })
          Button(this.searchSaving ? '保存中…' : '保存')
            .type(ButtonType.Normal)
            .borderRadius(0)
            .layoutWeight(1)
            .height(40)
            .padding({ left: 4, right: 4 })
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .backgroundColor(UI_RED)
            .fontColor(UI_ON_INK)
            .border({ width: 2, color: UI_INK })
            .enabled(!this.searchSaving && !this.searchTesting)
            .opacity(!this.searchSaving && !this.searchTesting ? 1 : 0.4)
            .animation(motion(MOTION_FAST))
            .onClick(() => {
              this.saveSearchSettings();
            })
        }
        .width('100%')
      }
      .width('100%')
      .padding(12)
      .backgroundColor(UI_PAPER_LIGHT)
      .border({ width: 2, color: UI_INK })
      .shadow({ radius: 1, color: UI_INK, offsetX: 4, offsetY: 4 })
    }
    .width('100%')
    .padding({ right: 4, bottom: 4 })
  }

  @Builder
  FormLabel(label: string) {
    Text(label)
      .fontSize(10)
      .fontWeight(FontWeight.Bold)
      .letterSpacing(1)
      .fontColor(UI_MUTED)
      .width('100%')
  }

  @Builder
  ConfigForm() {
    Column() {
      Column() {
        Row({ space: 8 }) {
          Column()
            .width(8)
            .height(8)
            .backgroundColor(UI_RED)
          Text(this.editingId.length > 0 ? 'EDIT CONFIG / 编辑配置' : 'NEW CONFIG / 新增配置')
            .fontSize(10)
            .fontWeight(FontWeight.Bold)
            .letterSpacing(1.5)
            .fontColor(UI_ON_INK)
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 9, bottom: 9 })
        .backgroundColor(UI_INK)
        .alignItems(VerticalAlign.Center)

        Divider()
          .strokeWidth(1)
          .color(UI_INK)

        Column({ space: 12 }) {
          Column({ space: 4 }) {
            this.FormLabel('配置名称（可选）')
            TextInput({ text: this.nameInput, placeholder: '例如：DeepSeek' })
              .width('100%')
              .height(42)
              .backgroundColor(UI_PAPER)
              .borderRadius(0)
              .border({ width: 2, color: UI_INK })
              .fontSize(14)
              .fontColor(UI_INK)
              .placeholderColor(UI_MUTED)
              .onChange((value: string) => {
                this.nameInput = value;
              })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)

          Column({ space: 4 }) {
            this.FormLabel('Base URL')
            TextInput({ text: this.baseUrlInput, placeholder: 'https://api.openai.com/v1' })
              .width('100%')
              .height(42)
              .backgroundColor(UI_PAPER)
              .borderRadius(0)
              .border({ width: 2, color: UI_INK })
              .fontSize(14)
              .fontColor(UI_INK)
              .placeholderColor(UI_MUTED)
              .onChange((value: string) => {
                this.baseUrlInput = value;
              })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)

          Column({ space: 4 }) {
            this.FormLabel('模型名称')
            TextInput({ text: this.modelInput, placeholder: '例如：gpt-4o-mini / deepseek-chat' })
              .width('100%')
              .height(42)
              .backgroundColor(UI_PAPER)
              .borderRadius(0)
              .border({ width: 2, color: UI_INK })
              .fontSize(14)
              .fontColor(UI_INK)
              .placeholderColor(UI_MUTED)
              .onChange((value: string) => {
                this.modelInput = value;
              })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)

          Column({ space: 4 }) {
            this.FormLabel('API Key')
            TextInput({
              text: this.apiKeyInput,
              placeholder: this.editingId.length > 0 ? '留空则保留已保存的密钥' : 'API Key（本地模型可留空）'
            })
              .type(InputType.Password)
              .width('100%')
              .height(42)
              .backgroundColor(UI_PAPER)
              .borderRadius(0)
              .border({ width: 2, color: UI_INK })
              .fontSize(14)
              .fontColor(UI_INK)
              .placeholderColor(UI_MUTED)
              .onChange((value: string) => {
                this.apiKeyInput = value;
              })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)

          Row({ space: 10 }) {
            Column({ space: 4 }) {
              this.FormLabel('温度（0-2）')
              TextInput({ text: this.temperatureInput, placeholder: '0.7' })
                .width('100%')
                .height(42)
                .backgroundColor(UI_PAPER)
                .borderRadius(0)
                .border({ width: 2, color: UI_INK })
                .fontSize(14)
                .fontColor(UI_INK)
                .placeholderColor(UI_MUTED)
                .onChange((value: string) => {
                  this.temperatureInput = value;
                })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            Column({ space: 4 }) {
              this.FormLabel('最大输出 Token')
              TextInput({ text: this.maxTokensInput, placeholder: '2048' })
                .width('100%')
                .height(42)
                .backgroundColor(UI_PAPER)
                .borderRadius(0)
                .border({ width: 2, color: UI_INK })
                .fontSize(14)
                .fontColor(UI_INK)
                .placeholderColor(UI_MUTED)
                .onChange((value: string) => {
                  this.maxTokensInput = value;
                })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)

          Row() {
            Column({ space: 2 }) {
              Text('流式输出')
                .fontSize(13)
                .fontWeight(FontWeight.Bold)
                .fontColor(UI_INK)
              Text(this.streamEnabled ? 'STREAM / ON' : 'SYNC / OFF')
                .fontSize(9)
                .letterSpacing(1.2)
                .fontColor(this.streamEnabled ? UI_RED : UI_MUTED)
                .animation(motion(MOTION_FAST))
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)

            Row() {
              Column()
                .width(12)
                .height(12)
                .backgroundColor(UI_RED)
                .opacity(this.streamEnabled ? 1 : 0)
                .scale({
                  x: this.streamEnabled ? 1 : 0.4,
                  y: this.streamEnabled ? 1 : 0.4
                })
                .animation(motion(MOTION_FAST))
            }
            .width(28)
            .height(28)
            .backgroundColor(UI_PAPER)
            .border({ width: 2, color: UI_INK })
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center)
          }
          .width('100%')
          .padding({ top: 2, bottom: 2 })
          .alignItems(VerticalAlign.Center)
          .scale({
            x: this.streamPressed ? 0.98 : 1,
            y: this.streamPressed ? 0.98 : 1
          })
          .animation(motion(MOTION_FAST))
          .onTouch((event: TouchEvent) => {
            if (event.type === TouchType.Down) {
              this.streamPressed = true;
            } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
              this.streamPressed = false;
            }
          })
          .onClick(() => {
            this.streamPressed = false;
            this.streamEnabled = !this.streamEnabled;
          })

          Row({ space: 8 }) {
            Button(this.testing ? '测试中…' : '测试连接')
              .type(ButtonType.Normal)
              .borderRadius(0)
              .layoutWeight(1)
              .height(42)
              .padding({ left: 4, right: 4 })
              .fontSize(12)
              .fontWeight(FontWeight.Bold)
              .backgroundColor(UI_PAPER_LIGHT)
              .fontColor(UI_INK)
              .border({ width: 2, color: UI_INK })
              .enabled(!this.testing && !this.saving)
              .opacity(!this.testing && !this.saving ? 1 : 0.4)
              .animation(motion(MOTION_FAST))
              .onClick(() => {
                this.test();
              })

            Button(this.saving ? '保存中…' : '保存')
              .type(ButtonType.Normal)
              .borderRadius(0)
              .layoutWeight(1)
              .height(42)
              .padding({ left: 4, right: 4 })
              .fontSize(12)
              .fontWeight(FontWeight.Bold)
              .backgroundColor(UI_RED)
              .fontColor(UI_ON_INK)
              .border({ width: 2, color: UI_INK })
              .enabled(!this.saving && !this.testing)
              .opacity(!this.saving && !this.testing ? 1 : 0.4)
              .animation(motion(MOTION_FAST))
              .onClick(() => {
                this.save();
              })

            Button('取消')
              .type(ButtonType.Normal)
              .borderRadius(0)
              .layoutWeight(1)
              .height(42)
              .padding({ left: 4, right: 4 })
              .fontSize(12)
              .fontColor(UI_INK)
              .backgroundColor(UI_PAPER_LIGHT)
              .border({ width: 2, color: UI_INK })
              .enabled(!this.saving)
              .opacity(!this.saving ? 1 : 0.4)
              .animation(motion(MOTION_FAST))
              .onClick(() => {
                this.closeForm();
              })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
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
    .padding({ right: 5, bottom: 5 })
    .transition(popTransition())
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
          Text('CONFIRM / 删除模型配置')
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
          Text(`确定删除“${this.pendingDeleteTitle}”及其密钥吗？`)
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
