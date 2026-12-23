// A deliberately small HTML/CSS subset. The output is native Text only.
class Block {
  code: boolean = false;
  cells: string[] = [];
  table: Block[] = [];
  text: string = '';
  size: number = 16;
  bold: boolean = false;
  color: string = '';
  background: string = '';
  centered: boolean = false;
}

function safeColor(s: string): string {
  return /^#([0-9a-f]{3}|[0-9a-f]{6})$/i.test(s) ? s : '';
}

function applyStyle(b: Block, declarations: string): void {
  for (const line of declarations.toLowerCase().split(';')) {
    const pair = line.split(':');
    if (pair.length !== 2) continue;
    const key = pair[0].trim();
    const value = pair[1].trim();
    if (key === 'color') b.color = safeColor(value);
    if (key === 'background-color' || key === 'background') b.background = safeColor(value);
    if (key === 'font-weight') b.bold = /^(bold|[6-9]00)$/.test(value);
    if (key === 'text-align') b.centered = value === 'center';
    if (key === 'font-size' && /^\d{1,2}px$/.test(value)) b.size = Math.max(12, Math.min(36, parseInt(value)));
  }
}

export function staticBlocks(source: string): Block[] {
  const parts = source.slice(0, 65536).split(/(<[^<>]*>)/, 2000);
  const blocks: Block[] = [];
  const rules = new Map<string, string>();
  let skip = '';
  let cell = -1;
  let inRow = false;
  let pre = '';
  let block = new Block();
  for (const part of parts) {
    if (blocks.length >= 160) break;
    const token = /^<(\/?)([a-zA-Z0-9]+)\b/.exec(part);
    const tag = token ? token[2].toLowerCase() : '';
    const close = token ? token[1] === '/' : false;
    if (skip) {
      if (close && tag === skip) skip = '';
      else if (skip === 'style' && !tag) {
        for (const rule of part.split('}', 64)) {
          const fields = rule.split('{');
          if (fields.length === 2 && /^[a-z0-9]{1,12}$/i.test(fields[0].trim()))
            rules.set(fields[0].trim().toLowerCase(), fields[1].slice(0,512));
        }
      }
      continue;
    }
    if (!close && ['script','style','iframe','object','svg','title','template','noscript'].includes(tag)) {
      skip = tag;
      continue;
    }
    if (inRow) {
      if (tag === 'tr' && close) {
        if (block.cells.length > 0) blocks.push(block);
        block = new Block();
        inRow = false;
        cell = -1;
      } else if (tag === 'th' || tag === 'td') {
        if (close || block.cells.length >= 12) cell = -1;
        else {
          cell = block.cells.length;
          block.cells.push('');
          if (tag === 'th') block.bold = true;
        }
      } else if (cell >= 0 && (!part.startsWith('<') || tag === 'br')) {
        block.cells[cell] += tag === 'br' ? '\n' : decodeText(part);
      }
      continue;
    }
    if (pre) {
      if (tag === pre && close) {
        if (block.text.trim()) blocks.push(block);
        block = new Block();
        pre = '';
      } else if (!part.startsWith('<') || tag === 'br') block.text += tag === 'br' ? '\n' : decodeText(part);
      continue;
    }
    if (!close && (tag === 'pre' || tag === 'code' || tag === 'tr')) {
      if (block.text.trim()) blocks.push(block);
      block = new Block();
      if (tag === 'tr') inRow = true;
      else {
        pre = tag;
        block.code = true;
      }
      continue;
    }
    if (['p','div','section','article','br','h1','h2','h3','h4','li','pre','tr','blockquote'].includes(tag)) {
      if (block.text.trim()) blocks.push(block);
      block = new Block();
      if (!close) {
        if (/^h[1-4]$/.test(tag)) {
          block.size = 30 - Number(tag[1])*3;
          block.bold = true;
        }
        if (tag === 'li') block.text = '• ';
        applyStyle(block, rules.get(tag) || '');
        const inline = /\sstyle\s*=\s*["']([^"']{1,512})["']/i.exec(part);
        if (inline) applyStyle(block,inline[1]);
      }
    } else if (!part.startsWith('<')) {
      block.text += decodeText(part);
    }
  }
  if (block.text.trim() || block.cells.length > 0) blocks.push(block);
  const packed: Block[] = [];
  for (const row of blocks.slice(0,160)) {
    if (row.cells.length === 0) {
      packed.push(row);
    } else {
      if (!packed.length || !packed[packed.length - 1].table.length) packed.push(new Block());
      packed[packed.length - 1].table.push(row);
    }
  }
  return packed;
}

function decodeText(part: string): string {
  return part.replace(/&lt;/g,'<').replace(/&gt;/g,'>').replace(/&nbsp;/g,' ')
    .replace(/&quot;/g,'"').replace(/&#39;/g,"'").replace(/&amp;/g,'&');
}

@Component
export struct StaticPage {
  source: string = '';
  @State private rows: Block[] = [];
  @State private raw: boolean = false;
  aboutToAppear(): void {
    try { this.rows = staticBlocks(this.source); } catch (_) { this.rows = []; }
  }
  build() {
    Column({ space: 6 }) {
      Row() {
        Text(this.rows.length ? '静态排版 · 最多 160 段 · 脚本及外链关闭' : '此布局不支持预览，已显示源码')
          .fontSize(12).fontColor($r('app.color.puretalk_secondary')).layoutWeight(1)
        if (this.rows.length) {
          Button(this.raw ? '看预览' : '看源码', { buttonStyle: ButtonStyleMode.TEXTUAL })
            .onClick(() => { this.raw = !this.raw; })
        }
      }.width('100%')
      if (this.raw || !this.rows.length) {
        Text(this.source || '空文件').fontFamily('monospace').fontSize(14).width('100%')
          .fontColor($r('app.color.puretalk_text')).textSelectable(TextSelectableMode.SELECTABLE_UNFOCUSABLE)
      } else {
        ForEach(this.rows, (row: Block) => {
        if (row.table.length > 0) {
          Scroll() {
            Column() {
              ForEach(row.table, (line: Block, n: number) => {
                Row() {
                  ForEach(line.cells, (cell: string) => {
                    Text(cell.trim()).width(116).padding(8).fontSize(14)
                      .fontWeight(line.bold ? FontWeight.Bold : FontWeight.Normal)
                      .fontColor($r('app.color.puretalk_text')).textSelectable(TextSelectableMode.SELECTABLE_UNFOCUSABLE)
                  }, (_cell: string, index: number) => index.toString())
                }.backgroundColor(n % 2 === 0 ? $r('app.color.puretalk_page_bg') : $r('app.color.puretalk_card'))
              }, (_line: Block, index: number) => index.toString())
            }.alignItems(HorizontalAlign.Start).borderRadius(6)
          }.scrollable(ScrollDirection.Horizontal).width('100%').align(Alignment.Start)
        } else if (row.code) {
          Scroll() {
            Text(row.text).fontFamily('monospace').fontSize(14).padding(10)
              .fontColor($r('app.color.puretalk_text')).textSelectable(TextSelectableMode.SELECTABLE_UNFOCUSABLE)
          }.scrollable(ScrollDirection.Horizontal).width('100%').align(Alignment.Start)
            .backgroundColor($r('app.color.puretalk_page_bg')).borderRadius(8)
        } else {
        Text(row.text.trim()).fontSize(row.size).fontWeight(row.bold ? FontWeight.Bold : FontWeight.Normal)
          .fontColor(row.color || $r('app.color.puretalk_text')).backgroundColor(row.background || Color.Transparent)
          .textAlign(row.centered ? TextAlign.Center : TextAlign.Start).width('100%').padding(6)
        }
        }, (row: Block, i: number) => i.toString())
      }
    }.width('100%').padding(12)
  }
}
