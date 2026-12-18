import { ToolDefinition } from '../models/ToolDefinition';
import { AgentTool } from './AgentTool';
import { ToolPack } from './ToolPack';

class ScoredTool {
  tool: AgentTool;
  score: number;

  constructor(tool: AgentTool, score: number) {
    this.tool = tool;
    this.score = score;
  }
}

/**
 * 工具目录：管理工具包，按固定顺序导出全部工具定义，并保留基于查询的子集选择能力。
 */
export class ToolCatalog {
  private packs: ToolPack[] = [];
  private enabledMap: Map<string, boolean> = new Map<string, boolean>();

  constructor(packs: ToolPack[] = []) {
    for (let i = 0; i < packs.length; i++) {
      this.registerPack(packs[i]);
    }
  }

  /**
   * 注册工具包并记录默认启用状态。
   * @param pack 工具包。
   */
  registerPack(pack: ToolPack): void {
    this.packs.push(pack);
    this.enabledMap.set(pack.id, pack.defaultEnabled);
  }

  /**
   * 设置工具包启用状态。
   * @param packId 工具包 ID。
   * @param enabled 是否启用。
   */
  setPackEnabled(packId: string, enabled: boolean): void {
    this.enabledMap.set(packId, enabled);
  }

  /**
   * 查询工具包是否启用。
   * @param packId 工具包 ID。
   * @returns 启用返回 true。
   */
  isPackEnabled(packId: string): boolean {
    const enabled = this.enabledMap.get(packId);
    return enabled === undefined ? false : enabled;
  }

  /**
   * 列出全部工具包。
   * @returns 工具包列表。
   */
  listPacks(): ToolPack[] {
    return this.packs.slice();
  }

  /**
   * 判断工具名是否在排除列表中。
   * @param name 工具名。
   * @param excludeNames 排除名列表。
   * @returns 被排除返回 true。
   */
  private isExcluded(name: string, excludeNames: string[]): boolean {
    for (let i = 0; i < excludeNames.length; i++) {
      if (excludeNames[i] === name) {
        return true;
      }
    }
    return false;
  }

  /**
   * 计算工具与查询文本的匹配分数。
   * @param tool 工具。
   * @param pack 所属工具包。
   * @param lowerQuery 小写查询文本。
   * @returns 匹配分数。
   */
  private scoreTool(tool: AgentTool, pack: ToolPack, lowerQuery: string): number {
    let score = 0;
    for (let i = 0; i < pack.keywords.length; i++) {
      const keyword = pack.keywords[i].toLowerCase();
      if (keyword.length > 0 && lowerQuery.includes(keyword)) {
        score += 2 + (keyword.length > 4 ? 4 : keyword.length);
      }
    }
    if (tool.meta !== undefined) {
      for (let i = 0; i < tool.meta.keywords.length; i++) {
        const keyword = tool.meta.keywords[i].toLowerCase();
        if (keyword.length > 0 && lowerQuery.includes(keyword)) {
          score += 4 + (keyword.length > 4 ? 4 : keyword.length);
        }
      }
    }
    const lowerName = tool.name.toLowerCase();
    if (lowerQuery.includes(lowerName)) {
      score += 10;
    }
    const tokens = lowerName.split('_');
    for (let i = 0; i < tokens.length; i++) {
      if (tokens[i].length >= 3 && lowerQuery.includes(tokens[i])) {
        score += 5;
      }
    }
    return score;
  }

  /**
   * 根据查询动态选择工具：始终包含核心工具包，再按匹配分数选择其他工具。
   * @param query 用户输入与上下文文本。
   * @param maxTools 最大工具数。
   * @param excludeNames 需要排除的工具名。
   * @returns 选中的工具列表。
   */
  selectTools(query: string, maxTools: number = 16, excludeNames: string[] = []): AgentTool[] {
    const lowerQuery = query.trim().toLowerCase();
    const coreTools: AgentTool[] = [];
    const scored: ScoredTool[] = [];
    for (let p = 0; p < this.packs.length; p++) {
      const pack = this.packs[p];
      const isCore = pack.id === 'core';
      if (!isCore && !this.isPackEnabled(pack.id)) {
        continue;
      }
      for (let t = 0; t < pack.tools.length; t++) {
        const tool = pack.tools[t];
        if (this.isExcluded(tool.name, excludeNames)) {
          continue;
        }
        if (isCore) {
          coreTools.push(tool);
          continue;
        }
        const score = lowerQuery.length > 0 ? this.scoreTool(tool, pack, lowerQuery) : 0;
        if (score > 0) {
          scored.push(new ScoredTool(tool, score));
        }
      }
    }
    scored.sort((a: ScoredTool, b: ScoredTool) => {
      if (b.score !== a.score) {
        return b.score - a.score;
      }
      return a.tool.name < b.tool.name ? -1 : (a.tool.name > b.tool.name ? 1 : 0);
    });
    const selected: AgentTool[] = [];
    for (let i = 0; i < coreTools.length; i++) {
      if (selected.length >= maxTools) {
        break;
      }
      selected.push(coreTools[i]);
    }
    for (let i = 0; i < scored.length; i++) {
      if (selected.length >= maxTools) {
        break;
      }
      selected.push(scored[i].tool);
    }
    return selected;
  }

  /**
   * 按工具包注册顺序导出全部工具定义，顺序不随查询变化。
   * @returns 全部工具定义列表。
   */
  allDefinitions(): ToolDefinition[] {
    const definitions: ToolDefinition[] = [];
    for (let p = 0; p < this.packs.length; p++) {
      const pack = this.packs[p];
      for (let t = 0; t < pack.tools.length; t++) {
        const tool = pack.tools[t];
        definitions.push(new ToolDefinition(tool.name, tool.description, tool.parameters));
      }
    }
    return definitions;
  }

  /**
   * 选择并导出供模型使用的工具定义。
   * @param query 用户输入与上下文文本。
   * @param maxTools 最大工具数。
   * @param excludeNames 排除的工具名。
   * @returns 工具定义列表。
   */
  definitionsFor(query: string, maxTools: number = 16, excludeNames: string[] = []): ToolDefinition[] {
    const selected = this.selectTools(query, maxTools, excludeNames);
    const definitions: ToolDefinition[] = [];
    for (let i = 0; i < selected.length; i++) {
      const tool = selected[i];
      definitions.push(new ToolDefinition(tool.name, tool.description, tool.parameters));
    }
    return definitions;
  }
}
