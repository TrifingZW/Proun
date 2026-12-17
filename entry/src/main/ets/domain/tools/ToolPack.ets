import { AgentTool } from './AgentTool';

/**
 * 工具包：一组按领域聚合、可独立启停的工具。
 */
export class ToolPack {
  id: string;
  title: string;
  description: string;
  defaultEnabled: boolean;
  keywords: string[];
  tools: AgentTool[];

  constructor(id: string, title: string, description: string, defaultEnabled: boolean,
    keywords: string[], tools: AgentTool[]) {
    this.id = id;
    this.title = title;
    this.description = description;
    this.defaultEnabled = defaultEnabled;
    this.keywords = keywords;
    this.tools = tools;
  }
}
