import { ModelRuntime, ModelRuntimeProvider } from '../domain/tasks/ModelRuntime';
import { ModelConfig } from '../domain/models/ModelConfig';
import { KEY_ACTIVE_CONFIG } from '../common/AppConstants';
import { AppPreferences } from '../infra/storage/AppPreferences';
import { ModelConfigRepository } from '../infra/storage/ModelConfigRepository';
import { SecretStore } from '../infra/storage/SecretStore';

/**
 * 从本地配置与密钥存储解析当前生效模型运行时。
 */
export class TaskModelResolver implements ModelRuntimeProvider {
  private modelConfigs: ModelConfigRepository;
  private secrets: SecretStore;
  private prefs: AppPreferences;

  constructor(modelConfigs: ModelConfigRepository, secrets: SecretStore, prefs: AppPreferences) {
    this.modelConfigs = modelConfigs;
    this.secrets = secrets;
    this.prefs = prefs;
  }

  async resolve(): Promise<ModelRuntime> {
    const configs = await this.modelConfigs.listConfigs();
    if (configs.length === 0) {
      throw new Error('尚未配置模型，无法生成关注摘要');
    }
    const activeId = await this.prefs.getString(KEY_ACTIVE_CONFIG, '');
    let selected: ModelConfig = configs[0];
    for (let i = 0; i < configs.length; i++) {
      if (configs[i].id === activeId) {
        selected = configs[i];
        break;
      }
    }
    const apiKey = await this.secrets.getKey(selected.id);
    return new ModelRuntime(selected, apiKey);
  }
}
