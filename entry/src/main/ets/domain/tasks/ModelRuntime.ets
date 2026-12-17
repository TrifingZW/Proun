import { ModelConfig } from '../models/ModelConfig';

/**
 * 任务执行所需的模型配置与密钥快照。
 */
export class ModelRuntime {
  config: ModelConfig;
  apiKey: string;

  constructor(config: ModelConfig, apiKey: string) {
    this.config = config;
    this.apiKey = apiKey;
  }
}

/**
 * 解析当前生效模型运行时的接口。
 */
export interface ModelRuntimeProvider {
  /**
   * 解析当前活跃模型配置与 API Key。
   * @returns 模型运行时。
   */
  resolve(): Promise<ModelRuntime>;
}
