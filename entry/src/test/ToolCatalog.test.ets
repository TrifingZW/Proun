import { describe, expect, it } from '@ohos/hypium';
import { ToolResult } from '../main/ets/domain/models/ToolDefinition';
import { AgentTool, ToolRunContext } from '../main/ets/domain/tools/AgentTool';
import { ToolCatalog } from '../main/ets/domain/tools/ToolCatalog';
import { ToolMeta } from '../main/ets/domain/tools/ToolMeta';
import { ToolPack } from '../main/ets/domain/tools/ToolPack';
import { objectSchema } from '../main/ets/domain/tools/ToolSchema';

class CatalogFakeTool implements AgentTool {
  readonly name: string;
  readonly description: string;
  readonly parameters: Record<string, Object> = objectSchema({}, []);
  readonly requiresConfirmation: boolean = false;
  readonly meta: ToolMeta;

  constructor(name: string, packId: string, keywords: string[] = []) {
    this.name = name;
    this.description = `${name} tool`;
    this.meta = new ToolMeta(packId, packId, true, false, keywords);
  }

  async execute(args: Record<string, Object>, context: ToolRunContext): Promise<ToolResult> {
    return ToolResult.success('ok');
  }
}

function namesOf(catalog: ToolCatalog, query: string, maxTools: number = 16,
  excludeNames: string[] = []): string[] {
  const tools = catalog.selectTools(query, maxTools, excludeNames);
  const names: string[] = [];
  for (let i = 0; i < tools.length; i++) {
    names.push(tools[i].name);
  }
  return names;
}

export default function toolCatalogTest() {
  describe('ToolCatalog', () => {
    it('alwaysSelectsCoreToolsAndSkipsOthersOnEmptyQuery', 0, () => {
      const core = new CatalogFakeTool('set_alarm', 'core');
      const note = new CatalogFakeTool('create_note', 'notes', ['笔记']);
      const catalog = new ToolCatalog([
        new ToolPack('core', '核心', 'desc', false, [], [core]),
        new ToolPack('notes', '笔记', 'desc', true, ['笔记'], [note])
      ]);
      const names = namesOf(catalog, '');
      expect(names.length).assertEqual(1);
      expect(names[0]).assertEqual('set_alarm');
    });

    it('selectsToolsByPackAndToolKeywords', 0, () => {
      const battery = new CatalogFakeTool('get_battery_status', 'device', ['电量', '电池']);
      const vibrate = new CatalogFakeTool('vibrate', 'device', ['震动']);
      const core = new CatalogFakeTool('set_alarm', 'core');
      const catalog = new ToolCatalog([
        new ToolPack('core', '核心', 'desc', true, [], [core]),
        new ToolPack('device', '设备', 'desc', true, ['设备'], [battery, vibrate])
      ]);
      const names = namesOf(catalog, '看看手机电量');
      expect(names.indexOf('set_alarm') >= 0).assertTrue();
      expect(names.indexOf('get_battery_status') >= 0).assertTrue();
      expect(names.indexOf('vibrate') < 0).assertTrue();
    });

    it('respectsDisabledPacksAndExcludeNamesAndMaxTools', 0, () => {
      const core = new CatalogFakeTool('set_alarm', 'core');
      const first = new CatalogFakeTool('web_search', 'web', ['搜索']);
      const second = new CatalogFakeTool('web_fetch', 'web', ['网页']);
      const catalog = new ToolCatalog([
        new ToolPack('core', '核心', 'desc', true, [], [core]),
        new ToolPack('web', '网页', 'desc', true, ['搜索', '网页'], [first, second])
      ]);
      expect(namesOf(catalog, '搜索网页').length).assertEqual(3);
      expect(namesOf(catalog, '搜索网页', 16, ['web_search']).indexOf('web_search') < 0).assertTrue();
      expect(namesOf(catalog, '搜索网页', 2).length).assertEqual(2);
      expect(namesOf(catalog, '搜索网页', 0).length).assertEqual(0);
      catalog.setPackEnabled('web', false);
      expect(catalog.isPackEnabled('web')).assertFalse();
      expect(namesOf(catalog, '搜索网页').indexOf('web_fetch') < 0).assertTrue();
      expect(catalog.listPacks().length).assertEqual(2);
    });

    it('buildsDefinitionsFromSelectedTools', 0, () => {
      const core = new CatalogFakeTool('set_alarm', 'core');
      const catalog = new ToolCatalog([
        new ToolPack('core', '核心', 'desc', true, [], [core])
      ]);
      const definitions = catalog.definitionsFor('anything');
      expect(definitions.length).assertEqual(1);
      expect(definitions[0].name).assertEqual('set_alarm');
    });

    it('exportsAllDefinitionsInFixedPackOrder', 0, () => {
      const alarm = new CatalogFakeTool('set_alarm', 'core');
      const phone = new CatalogFakeTool('call_phone', 'core');
      const web = new CatalogFakeTool('web_fetch', 'web');
      const catalog = new ToolCatalog([
        new ToolPack('core', '核心', 'desc', true, [], [alarm, phone]),
        new ToolPack('web', '网页', 'desc', true, [], [web])
      ]);
      const imported = catalog.allDefinitions();
      expect(imported.length).assertEqual(3);
      expect(imported[0].name).assertEqual('set_alarm');
      expect(imported[1].name).assertEqual('call_phone');
      expect(imported[2].name).assertEqual('web_fetch');
      const repeated = catalog.allDefinitions();
      expect(repeated[0].name).assertEqual('set_alarm');
      expect(repeated[1].name).assertEqual('call_phone');
      expect(repeated[2].name).assertEqual('web_fetch');
    });
  });
}
