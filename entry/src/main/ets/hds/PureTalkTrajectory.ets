import { LocalDshEndpoint } from '../kuikly/native/DshLocalHost';
import { PureTalkLocalApi } from '../kuikly/native/PureTalkLocalApi';
import { asRecord, jsonBool, jsonNumber, jsonObject, jsonString, mapOf } from '../kuikly/native/DshJson';

interface TraceEvent {
  id: string;
  lane: string;
  title: string;
  detail: string;
  time: number;
  turn: number;
}

interface TraceListRow {
  kind: string;
  key: string;
  turn: number;
  event?: TraceEvent;
}

const LANES: string[] = ['输入', '模型', '工具', '子调用', '轮次'];

function contentPreview(content: Object | undefined): string {
  if (typeof content === 'string') return content.slice(0, 240);
  if (!Array.isArray(content)) return '';
  return (content as Object[]).map((block: Object): string => {
    const value = asRecord(block);
    return jsonString(value, 'text', jsonString(value, 'type') === 'image' ? '图片' : '');
  }).filter((part: string) => part.length > 0).join(' ').slice(0, 240);
}

function traceColor(lane: string): string {
  switch (lane) {
    case '输入': return '#4C9A73';
    case '模型': return '#7865BB';
    case '工具': return '#B76C2C';
    case '子调用': return '#377AB2';
    case '轮次': return '#7E879A';
    default: return '#7E879A';
  }
}

@Component
export struct PureTalkTrajectory {
  endpoint: LocalDshEndpoint = { port: 0, token: '' };
  @Prop @Watch('reload') sessionId: string = '';
  @Prop @Watch('reload') revision: number = 0;
  @State private items: TraceEvent[] = [];
  @State private search: string = '';
  @State private filter: string = '全部';
  @State private selection: string = '';
  @State private showElapsed: boolean = false;
  @State private status: string = '';
  private generation: number = 0;
  private requestedSession: string = '';
  private delay: number = -1;

  aboutToAppear(): void { this.load(); }
  aboutToDisappear(): void {
    clearTimeout(this.delay);
    this.generation++;
  }

  private reload(): void {
    clearTimeout(this.delay);
    this.delay = setTimeout((): void => { this.load(); }, 180);
  }

  private async load(): Promise<void> {
    const generation = ++this.generation;
    if (this.requestedSession !== this.sessionId) {
      this.requestedSession = this.sessionId;
      this.items = [];
      this.selection = '';
    }
    if (!this.sessionId) {
      this.status = '打开会话后可查看轨迹';
      return;
    }
    if (!this.items.length) this.status = '正在读取轨迹';
    try {
      const history = await PureTalkLocalApi.call(this.endpoint, 'session.history', mapOf(['sessionId'], [this.sessionId]));
      if (generation !== this.generation) return;
      const items: TraceEvent[] = [];
      let turn = -1;
      ((history['events'] as Object[]) ?? []).forEach((value: Object, index: number) => {
        const event = jsonObject(asRecord(value), 'event');
        const data = jsonObject(event, 'data');
        const message = jsonObject(data, 'message');
        const type = jsonString(event, 'type');
        turn = jsonNumber(data, 'turn', turn);
        let lane = '';
        let title = '';
        let detail = '';
        switch (type) {
          case 'user/message':
            lane = '输入'; title = '用户输入'; detail = contentPreview(data['content']); break;
          case 'turn/start':
          case 'turn/end':
            lane = '轮次'; title = type === 'turn/start' ? '开始一轮' : '结束一轮'; break;
          case 'step/start':
            lane = '模型'; title = '请求模型'; break;
          case 'assistant/message':
            lane = '模型'; title = '模型回复'; detail = contentPreview(message['content'] ?? data['content']); break;
          case 'tool/call':
            lane = '工具'; title = jsonString(data, 'name', jsonString(data, 'tool', '调用工具'));
            detail = JSON.stringify(data['arguments'] ?? {}).slice(0, 240); break;
          case 'tool/result':
            lane = '工具'; title = '工具返回';
            detail = contentPreview(message['content']); break;
          case 'subagent/start':
          case 'subagent/end':
            lane = '子调用'; title = type === 'subagent/start' ? '子智能体启动' : '子智能体结束';
            detail = jsonString(data, 'sessionId', jsonString(data, 'taskId')); break;
        }
        if (lane) items.push({ id: `${jsonNumber(event, 'seq', index)}:${index}`, lane: lane, title: title,
          detail: detail, time: jsonNumber(event, 'time'), turn: turn });
      });
      this.items = items;
      this.status = !items.length ? '当前会话还没有轨迹' :
        jsonBool(history, 'hasMore') ? '正在显示最近的记录' : '';
    } catch (_) {
      if (generation === this.generation) this.status = '无法读取轨迹，请刷新重试';
    }
  }

  private visible(): TraceEvent[] {
    const needle = this.search.trim().toLowerCase();
    return this.items.filter((row: TraceEvent): boolean =>
      (this.filter === '全部' || this.filter === row.lane) &&
      `${row.title} ${row.detail} ${row.lane} ${row.turn}`.toLowerCase().includes(needle));
  }

  private rows(): TraceListRow[] {
    const out: TraceListRow[] = [];
    let lastTurn = -999999;
    this.visible().forEach((row: TraceEvent, index: number) => {
      if (row.turn !== lastTurn) {
        out.push({ kind: 'turn', key: `turn:${row.turn}:${index}`, turn: row.turn });
        lastTurn = row.turn;
      }
      out.push({ kind: 'event', key: row.id + (this.selection === row.id ? ':sel' : ''), turn: row.turn, event: row });
    });
    return out;
  }

  private timeLabel(time: number): string {
    if (time <= 0) return '';
    if (this.showElapsed) {
      const first = this.items.find((row: TraceEvent): boolean => row.time > 0);
      if (first) return `+${(Math.max(0, time - first.time) / 1000).toFixed(1)}s`;
    }
    return new Date(time).toLocaleTimeString();
  }

  private firstTime(): string {
    const first = this.visible().find((row: TraceEvent): boolean => row.time > 0);
    return first ? this.timeLabel(first.time) : '';
  }

  private lastTime(): string {
    const timed = this.visible().filter((row: TraceEvent): boolean => row.time > 0);
    return timed.length > 0 ? this.timeLabel(timed[timed.length - 1].time) : '';
  }

  @Builder private laneDot(lane: string) {
    Row()
      .width(8)
      .height(8)
      .borderRadius(4)
      .backgroundColor(traceColor(lane))
  }

  @Builder private filterChip(label: string, selected: boolean, action: () => void) {
    Button(label)
      .type(ButtonType.Capsule)
      .height(30)
      .padding({ left: 12, right: 12 })
      .fontSize(12)
      .fontColor(selected ? Color.White : $r('app.color.puretalk_text'))
      .backgroundColor(selected ? '#4D6BFE' : $r('app.color.puretalk_control'))
      .stateStyles({
        pressed: { .scale({ x: 0.96, y: 0.96 }) },
        normal: { .scale({ x: 1, y: 1 }) }
      })
      .animation({ duration: 120, curve: Curve.EaseOut })
      .onClick(action)
  }

  @Builder private timeline() {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Column({ space: 6 }) {
          ForEach(LANES, (lane: string) => {
            Text(lane).fontSize(10).height(10).fontColor($r('app.color.puretalk_secondary'))
          }, (lane: string) => lane)
        }.width(36)
        Scroll() {
          Row({ space: 4 }) {
            ForEach(this.visible(), (row: TraceEvent) => {
              Column({ space: 6 }) {
                ForEach(LANES, (lane: string) => {
                  Blank()
                    .width(row.id === this.selection ? 18 : 12)
                    .height(10)
                    .borderRadius(3)
                    .backgroundColor(row.lane === lane ? traceColor(lane) : '#1A000000')
                }, (lane: string) => lane)
              }
              .padding({ left: 1, right: 1 })
              .accessibilityText(`${row.lane} ${row.title}`)
              .onClick((): void => { this.selection = this.selection === row.id ? '' : row.id; })
            }, (row: TraceEvent) => row.id + ':' + (row.id === this.selection ? '1' : '0'))
          }
        }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).layoutWeight(1)
      }.width('100%')
      Row() {
        Text(this.firstTime()).fontSize(10).fontColor($r('app.color.puretalk_secondary'))
        Blank()
        Text(this.lastTime()).fontSize(10).fontColor($r('app.color.puretalk_secondary'))
      }.width('100%')
    }
    .width('100%')
    .padding(12)
    .borderRadius(16)
    .backgroundColor($r('app.color.puretalk_card'))
  }

  @Builder private turnHeader(row: TraceListRow) {
    Row({ space: 8 }) {
      Text(row.turn >= 0 ? `轮次 ${row.turn}` : '会话')
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.puretalk_secondary'))
      Divider().layoutWeight(1).color($r('app.color.puretalk_outline')).strokeWidth(0.5)
    }
    .width('100%')
    .padding({ left: 4, right: 4, top: 6 })
  }

  @Builder private eventCard(row: TraceEvent) {
    Row({ space: 10 }) {
      this.laneDot(row.lane)
      Column({ space: 4 }) {
        Row({ space: 8 }) {
          Text(row.lane).fontSize(11).fontColor(traceColor(row.lane))
          Text(row.title).fontSize(14).fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.puretalk_text')).layoutWeight(1)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.timeLabel(row.time)).fontSize(11)
            .fontColor($r('app.color.puretalk_secondary'))
        }.width('100%')
        if (row.detail) {
          Text(row.detail)
            .fontSize(13)
            .maxLines(row.id === this.selection ? 10 : 2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .fontColor($r('app.color.puretalk_secondary'))
            .width('100%')
        }
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding(12)
    .borderRadius(14)
    .backgroundColor($r('app.color.puretalk_card'))
    .border({
      width: row.id === this.selection ? 1 : 0,
      color: row.id === this.selection ? '#4D6BFE' : Color.Transparent
    })
    .onClick((): void => { this.selection = this.selection === row.id ? '' : row.id; })
  }

  build() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Search({ value: this.search, placeholder: '搜索轨迹' })
          .layoutWeight(1)
          .height(40)
          .backgroundColor($r('app.color.puretalk_control'))
          .borderRadius(20)
          .onChange((value: string): void => { this.search = value; })
        Button({ type: ButtonType.Capsule, buttonStyle: ButtonStyleMode.NORMAL }) {
          Row({ space: 4 }) {
            SymbolGlyph($r('sys.symbol.arrow_clockwise')).fontSize(15)
              .fontColor([$r('app.color.puretalk_text')])
            Text('刷新').fontSize(13).fontColor($r('app.color.puretalk_text'))
          }
        }
        .height(40)
        .padding({ left: 14, right: 14 })
        .onClick((): void => { this.load(); })
      }.width('100%')

      Scroll() {
        Row({ space: 6 }) {
          this.filterChip(this.showElapsed ? '相对时间' : '时长', this.showElapsed,
            (): void => { this.showElapsed = !this.showElapsed; })
          ForEach(['全部', '轮次', '输入', '模型', '工具', '子调用'], (lane: string) => {
            this.filterChip(lane, this.filter === lane, (): void => { this.filter = lane; })
          }, (lane: string) => lane + ':' + (this.filter === lane ? '1' : '0'))
        }
      }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%')

      if (this.visible().length > 0) this.timeline()

      if (this.status || (this.items.length > 0 && this.visible().length === 0)) {
        Text(this.status || '没有匹配的记录')
          .fontSize(13)
          .fontColor($r('app.color.puretalk_secondary'))
          .width('100%')
          .padding({ left: 4, top: 4 })
      }

      List({ space: 8 }) {
        ForEach(this.rows(), (row: TraceListRow) => {
          ListItem() {
            if (row.kind === 'turn') {
              this.turnHeader(row)
            } else if (row.event !== undefined) {
              this.eventCard(row.event as TraceEvent)
            }
          }
        }, (row: TraceListRow) => row.key)
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }.width('100%').height('100%').padding({ left: 14, right: 14, top: 8, bottom: 8 })
  }
}
