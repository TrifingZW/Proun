import { describe, expect, it } from '@ohos/hypium';
import { Note, NoteGateway } from '../main/ets/domain/tools/NoteGateway';
import {
  CreateNoteTool,
  DeleteNoteTool,
  ListNotesTool,
  ReadNoteTool,
  SearchNotesTool,
  UpdateNoteTool
} from '../main/ets/domain/tools/NoteTools';
import { parseToolArgumentsJson } from '../main/ets/domain/tools/ToolSchema';
import { TestToolContext } from './ToolTestDoubles';

class MemoryNoteGateway implements NoteGateway {
  notes: Note[] = [];
  private counter: number = 0;
  private now: number = 1000;

  async create(title: string, content: string): Promise<Note> {
    this.counter++;
    this.now += 1000;
    const note = new Note(`note_${this.counter}`, title, content, this.now, this.now);
    this.notes.push(note);
    return note;
  }

  async list(limit: number): Promise<Note[]> {
    return this.notes.slice(0, limit);
  }

  async search(query: string, limit: number): Promise<Note[]> {
    const result: Note[] = [];
    for (let i = 0; i < this.notes.length; i++) {
      const note = this.notes[i];
      if (note.title.indexOf(query) >= 0 || note.content.indexOf(query) >= 0) {
        result.push(note);
        if (result.length >= limit) {
          break;
        }
      }
    }
    return result;
  }

  async get(noteId: string): Promise<Note | null> {
    for (let i = 0; i < this.notes.length; i++) {
      if (this.notes[i].id === noteId) {
        return this.notes[i];
      }
    }
    return null;
  }

  async update(noteId: string, title: string, content: string): Promise<Note | null> {
    const note = await this.get(noteId);
    if (note === null) {
      return null;
    }
    this.now += 1000;
    const updated = new Note(note.id, title, content, note.createdAt, this.now);
    const index = this.notes.indexOf(note);
    this.notes[index] = updated;
    return updated;
  }

  async remove(noteId: string): Promise<boolean> {
    const note = await this.get(noteId);
    if (note === null) {
      return false;
    }
    this.notes.splice(this.notes.indexOf(note), 1);
    return true;
  }
}

export default function noteToolsTest() {
  describe('NoteTools', () => {
    it('createsListsSearchesReadsUpdatesAndDeletesNotes', 0, async () => {
      const gateway = new MemoryNoteGateway();
      const context = new TestToolContext();
      context.notes = gateway;

      const create = new CreateNoteTool();
      const created = await create.execute(
        parseToolArgumentsJson('{"content":"第一行内容\\n第二行"}'), context
      );
      expect(created.ok).assertTrue();
      expect(created.content.indexOf('第一行内容') >= 0).assertTrue();
      expect(gateway.notes[0].title).assertEqual('第一行内容');

      const listResult = await new ListNotesTool().execute(
        parseToolArgumentsJson('{"limit":5}'), context
      );
      expect(listResult.ok).assertTrue();
      expect(listResult.content.indexOf('note_1') >= 0).assertTrue();

      const search = new SearchNotesTool();
      const hit = await search.execute(parseToolArgumentsJson('{"query":"第二行"}'), context);
      expect(hit.ok).assertTrue();
      expect(hit.content.indexOf('note_1') >= 0).assertTrue();
      const miss = await search.execute(parseToolArgumentsJson('{"query":"不存在"}'), context);
      expect(miss.ok).assertTrue();
      expect(miss.content.indexOf('没有找到') >= 0).assertTrue();

      const read = new ReadNoteTool();
      const readResult = await read.execute(parseToolArgumentsJson('{"noteId":"note_1"}'), context);
      expect(readResult.ok).assertTrue();
      expect(readResult.content.indexOf('第二行') >= 0).assertTrue();
      expect((await read.execute(parseToolArgumentsJson('{"noteId":"missing"}'), context)).ok).assertFalse();

      const update = new UpdateNoteTool();
      expect((await update.execute(parseToolArgumentsJson('{"noteId":"note_1"}'), context)).ok).assertFalse();
      const updated = await update.execute(
        parseToolArgumentsJson('{"noteId":"note_1","title":"新标题","content":"新正文"}'), context
      );
      expect(updated.ok).assertTrue();
      expect(gateway.notes[0].title).assertEqual('新标题');
      expect(gateway.notes[0].content).assertEqual('新正文');

      const remove = new DeleteNoteTool();
      expect((await remove.execute(parseToolArgumentsJson('{"noteId":"note_1"}'), context)).ok).assertTrue();
      expect(gateway.notes.length).assertEqual(0);
      expect((await remove.execute(parseToolArgumentsJson('{"noteId":"note_1"}'), context)).ok).assertFalse();
    });

    it('validatesArgumentsAndMissingGateway', 0, async () => {
      const context = new TestToolContext();
      const create = new CreateNoteTool();
      expect((await create.execute(parseToolArgumentsJson('{"content":"x"}'), context)).ok).assertFalse();
      const gateway = new MemoryNoteGateway();
      context.notes = gateway;
      expect((await create.execute(parseToolArgumentsJson('{"content":""}'), context)).ok).assertFalse();
      expect(create.requiresConfirmation).assertFalse();
      expect((await new ListNotesTool().execute(parseToolArgumentsJson('{"limit":0}'), context)).ok)
        .assertFalse();
      const longTitleArgs: Record<string, Object> = {};
      longTitleArgs['title'] = buildLongText(101);
      longTitleArgs['content'] = 'ok';
      expect((await create.execute(longTitleArgs, context)).ok).assertFalse();
      const longContent = buildLongText(10001);
      const args: Record<string, Object> = {};
      args['content'] = longContent;
      expect((await create.execute(args, context)).ok).assertFalse();
      expect((await new DeleteNoteTool().execute(parseToolArgumentsJson('{}'), context)).ok).assertFalse();
    });
  });
}

function buildLongText(length: number): string {
  let text = '';
  for (let i = 0; i < length; i++) {
    text += 'a';
  }
  return text;
}
