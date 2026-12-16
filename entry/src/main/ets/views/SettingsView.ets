import { errorMessage } from '../common/CancelToken';
import { ModelConfig } from '../domain/models/ModelConfig';
import { AgentController } from '../service/AgentController';
import { UI_BG, UI_BORDER, UI_CARD, UI_DANGER, UI_ERROR_BORDER, UI_PRIMARY, UI_PRIMARY_SOFT, UI_SUBTLE, UI_TEXT } from './UiTheme';

/**
 * 模型配置视图：增删改模型配置、设为当前与测试连接。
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
    this.editingId = '';
    this.nameInput = '';
    this.baseUrlInput = 'https://api.openai.com/v1';
    this.apiKeyInput = '';
    this.modelInput = '';
    this.temperatureInput = '0.7';
    this.maxTokensInput = '2048';
    this.streamEnabled = true;
    this.formVisible = true;
  }

  /**
   * 打开编辑配置表单，API Key 留空表示保持原密钥。
   * @param config 已有配置。
   */
  private startEdit(config: ModelConfig): void {
    this.editingId = config.id;
    this.nameInput = config.name;
    this.baseUrlInput = config.baseUrl;
    this.apiKeyInput = '';
    this.modelInput = config.model;
    this.temperatureInput = `${config.temperature}`;
    this.maxTokensInput = `${config.maxTokens}`;
    this.streamEnabled = config.streamEnabled;
    this.formVisible = true;
  }

  /**
   * 关闭并重置表单。
   */
  private closeForm(): void {
    this.formVisible = false;
    this.editingId = '';
    this.apiKeyInput = '';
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
   * 弹出删除配置确认框。
   * @param config 配置。
   */
  private async confirmDelete(config: ModelConfig): Promise<void> {
    try {
      const result = await this.getUIContext().getPromptAction().showDialog({
        title: '删除模型配置',
        message: `确定删除“${config.name}”及其密钥吗？`,
        buttons: [
          { text: '取消', color: '#6B7280' },
          { text: '删除', color: '#DC2626' }
        ]
      });
      if (result.index === 1) {
        await this.doDelete(config.id);
      }
    } catch (err) {
    }
  }

  /**
   * 执行删除配置。
   * @param configId 配置 ID。
   */
  private async doDelete(configId: string): Promise<void> {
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
    Scroll() {
      Column({ space: 12 }) {
        Row() {
          Column({ space: 2 }) {
            Text('模型配置')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(UI_TEXT)
            Text('OpenAI 兼容接口，API Key 仅保存在本机安全存储')
              .fontSize(12)
              .fontColor(UI_SUBTLE)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          Button('新增配置')
            .height(36)
            .fontSize(14)
            .backgroundColor(UI_PRIMARY)
            .fontColor('#FFFFFF')
            .onClick(() => {
              this.startNew();
            })
        }
        .width('100%')

        if (this.controller.configs.length === 0 && !this.formVisible) {
          this.EmptyConfigs()
        }

        ForEach(this.controller.configs, (config: ModelConfig) => {
          this.ConfigCard(config)
        }, (config: ModelConfig) => config.id)

        if (this.formVisible) {
          this.ConfigForm()
        }

        Text('提示：工具调用需要模型支持 OpenAI function calling（tools）协议，不支持时请更换模型。')
          .fontSize(12)
          .fontColor(UI_SUBTLE)
          .width('100%')
      }
      .width('100%')
      .padding(16)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .backgroundColor(UI_BG)
  }

  @Builder
  EmptyConfigs() {
    Column({ space: 8 }) {
      Text('还没有模型配置')
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor(UI_TEXT)
      Text('点击“新增配置”，填写 Base URL、模型名称与 API Key 即可开始使用。')
        .fontSize(13)
        .fontColor(UI_SUBTLE)
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .padding({ top: 28, bottom: 28, left: 16, right: 16 })
    .backgroundColor(UI_CARD)
    .borderRadius(12)
    .border({ width: 1, color: UI_BORDER })
  }

  @Builder
  ConfigCard(config: ModelConfig) {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Text(config.name)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(UI_TEXT)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        if (config.id === this.controller.activeConfigId) {
          Text('当前')
            .fontSize(11)
            .fontColor(UI_PRIMARY)
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .backgroundColor(UI_PRIMARY_SOFT)
            .borderRadius(6)
        }
      }
      .width('100%')

      Text(`模型：${config.model}`)
        .fontSize(13)
        .fontColor(UI_SUBTLE)
        .width('100%')
      Text(`Base URL：${config.baseUrl}`)
        .fontSize(12)
        .fontColor(UI_SUBTLE)
        .width('100%')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Text(`温度 ${config.temperature} · 最大 Token ${config.maxTokens} · ${config.streamEnabled ? '流式' : '非流式'}`)
        .fontSize(12)
        .fontColor(UI_SUBTLE)
        .width('100%')

      Row({ space: 8 }) {
        if (config.id !== this.controller.activeConfigId) {
          Button('设为当前')
            .height(32)
            .fontSize(12)
            .padding({ left: 10, right: 10 })
            .backgroundColor(UI_PRIMARY)
            .fontColor('#FFFFFF')
            .onClick(() => {
              this.activate(config.id);
            })
        }
        Button('编辑')
          .height(32)
          .fontSize(12)
          .padding({ left: 10, right: 10 })
          .backgroundColor(UI_CARD)
          .fontColor(UI_SUBTLE)
          .border({ width: 1, color: UI_BORDER })
          .onClick(() => {
            this.startEdit(config);
          })
        Button('删除')
          .height(32)
          .fontSize(12)
          .padding({ left: 10, right: 10 })
          .backgroundColor(UI_CARD)
          .fontColor(UI_DANGER)
          .border({ width: 1, color: UI_ERROR_BORDER })
          .onClick(() => {
            this.confirmDelete(config);
          })
      }
      .width('100%')
      .justifyContent(FlexAlign.End)
    }
    .width('100%')
    .padding(12)
    .backgroundColor(UI_CARD)
    .borderRadius(12)
    .border({
      width: 1,
      color: config.id === this.controller.activeConfigId ? UI_PRIMARY : UI_BORDER
    })
  }

  @Builder
  FormLabel(label: string) {
    Text(label)
      .fontSize(12)
      .fontColor(UI_SUBTLE)
      .width('100%')
  }

  @Builder
  ConfigForm() {
    Column({ space: 10 }) {
      Text(this.editingId.length > 0 ? '编辑配置' : '新增配置')
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor(UI_TEXT)
        .width('100%')

      this.FormLabel('配置名称（可选）')
      TextInput({ text: this.nameInput, placeholder: '例如：DeepSeek' })
        .width('100%')
        .height(42)
        .backgroundColor(UI_BG)
        .borderRadius(10)
        .border({ width: 1, color: UI_BORDER })
        .fontSize(14)
        .fontColor(UI_TEXT)
        .onChange((value: string) => {
          this.nameInput = value;
        })

      this.FormLabel('Base URL')
      TextInput({ text: this.baseUrlInput, placeholder: 'https://api.openai.com/v1' })
        .width('100%')
        .height(42)
        .backgroundColor(UI_BG)
        .borderRadius(10)
        .border({ width: 1, color: UI_BORDER })
        .fontSize(14)
        .fontColor(UI_TEXT)
        .onChange((value: string) => {
          this.baseUrlInput = value;
        })

      this.FormLabel('模型名称')
      TextInput({ text: this.modelInput, placeholder: '例如：gpt-4o-mini / deepseek-chat' })
        .width('100%')
        .height(42)
        .backgroundColor(UI_BG)
        .borderRadius(10)
        .border({ width: 1, color: UI_BORDER })
        .fontSize(14)
        .fontColor(UI_TEXT)
        .onChange((value: string) => {
          this.modelInput = value;
        })

      this.FormLabel('API Key')
      TextInput({
        text: this.apiKeyInput,
        placeholder: this.editingId.length > 0 ? '留空则保留已保存的密钥' : 'API Key（本地模型可留空）'
      })
        .type(InputType.Password)
        .width('100%')
        .height(42)
        .backgroundColor(UI_BG)
        .borderRadius(10)
        .border({ width: 1, color: UI_BORDER })
        .fontSize(14)
        .fontColor(UI_TEXT)
        .onChange((value: string) => {
          this.apiKeyInput = value;
        })

      Row({ space: 10 }) {
        Column({ space: 6 }) {
          this.FormLabel('温度（0-2）')
          TextInput({ text: this.temperatureInput, placeholder: '0.7' })
            .width('100%')
            .height(42)
            .backgroundColor(UI_BG)
            .borderRadius(10)
            .border({ width: 1, color: UI_BORDER })
            .fontSize(14)
            .fontColor(UI_TEXT)
            .onChange((value: string) => {
              this.temperatureInput = value;
            })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Column({ space: 6 }) {
          this.FormLabel('最大输出 Token')
          TextInput({ text: this.maxTokensInput, placeholder: '2048' })
            .width('100%')
            .height(42)
            .backgroundColor(UI_BG)
            .borderRadius(10)
            .border({ width: 1, color: UI_BORDER })
            .fontSize(14)
            .fontColor(UI_TEXT)
            .onChange((value: string) => {
              this.maxTokensInput = value;
            })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')

      Row() {
        Text('流式输出')
          .fontSize(14)
          .fontColor(UI_TEXT)
        Blank()
        Toggle({ type: ToggleType.Switch, isOn: this.streamEnabled })
          .onChange((isOn: boolean) => {
            this.streamEnabled = isOn;
          })
      }
      .width('100%')

      Row({ space: 10 }) {
        Button(this.testing ? '测试中…' : '测试连接')
          .layoutWeight(1)
          .height(38)
          .fontSize(13)
          .backgroundColor(UI_CARD)
          .fontColor(UI_PRIMARY)
          .border({ width: 1, color: UI_PRIMARY })
          .enabled(!this.testing && !this.saving)
          .onClick(() => {
            this.test();
          })
        Button(this.saving ? '保存中…' : '保存')
          .layoutWeight(1)
          .height(38)
          .fontSize(13)
          .backgroundColor(UI_PRIMARY)
          .fontColor('#FFFFFF')
          .enabled(!this.saving && !this.testing)
          .onClick(() => {
            this.save();
          })
        Button('取消')
          .layoutWeight(1)
          .height(38)
          .fontSize(13)
          .backgroundColor(UI_CARD)
          .fontColor(UI_SUBTLE)
          .border({ width: 1, color: UI_BORDER })
          .enabled(!this.saving)
          .onClick(() => {
            this.closeForm();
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
}
