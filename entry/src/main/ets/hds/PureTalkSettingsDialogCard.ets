import { curves } from '@kit.ArkUI';

/** One option row of a settings choice dialog. */
export interface SettingsChoiceRow {
  key: string;
  label: string;
}

/**
 * Self-contained editor card for a single setting value. It is presented in a
 * page-level content cover so the card can sit at the top of the screen while
 * the value is edited, and it owns its draft so every interaction repaints
 * without touching the settings page state.
 */
@Component
export struct SettingsEditorCard {
  @Prop title: string = '';
  @Prop rows: SettingsChoiceRow[] = [];
  @Prop min: number = 0;
  @Prop max: number = 0;
  @Prop initial: string = '';
  @Prop busy: boolean = false;
  @Prop status: string = '';
  onCancel: () => void = (): void => {};
  onCommit: (value: string) => void = (_value: string): void => {};
  @State private value: string = '';
  @State private dialogScale: number = 0.8;
  @State private dialogOpacity: number = 0;

  aboutToAppear(): void {
    this.value = this.initial;
    setTimeout((): void => {
      this.getUIContext().animateTo({
        curve: curves.springMotion(0.42, 0.82),
        duration: 340
      }, (): void => {
        this.dialogScale = 1;
        this.dialogOpacity = 1;
      });
    }, 16);
  }

  private usesChoices(): boolean {
    return this.rows.length > 0;
  }

  private usesSlider(): boolean {
    return !this.usesChoices() && this.max > this.min && this.max - this.min <= 1000;
  }

  @Builder private actionButton(label: string, primary: boolean, action: () => void) {
    Button(label)
      .layoutWeight(1)
      .height(40)
      .borderRadius(20)
      .fontSize(15)
      .fontWeight(FontWeight.Medium)
      .fontColor(primary ? Color.White : '#D9FFFFFF')
      .backgroundColor(primary ? '#4D6BFE' : '#1AFFFFFF')
      .stateStyles({
        pressed: { .scale({ x: 0.95, y: 0.95 }) },
        normal: { .scale({ x: 1, y: 1 }) }
      })
      .animation({ duration: 140, curve: Curve.EaseOut })
      .onClick(action)
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Column({ space: 16 }) {
        Text(this.title)
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(Color.White)
          .width('100%')
        if (this.usesChoices()) {
          ForEach(this.rows, (row: SettingsChoiceRow) => {
            Row({ space: 8 }) {
              Text(row.label).fontSize(15).fontColor(Color.White).layoutWeight(1)
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              if (this.value === row.key) {
                Text('已选择').fontSize(12).fontColor('#99FFFFFF')
              }
            }
            .width('100%')
            .padding({ left: 14, right: 14, top: 12, bottom: 12 })
            .borderRadius(14)
            .backgroundColor('#1AFFFFFF')
            .onClick((): void => { this.value = row.key; })
          }, (row: SettingsChoiceRow) => row.key)
        } else if (this.usesSlider()) {
          Column({ space: 10 }) {
            Text(this.value).fontSize(34).fontWeight(FontWeight.Bold).fontColor(Color.White)
            Slider({
              value: Number(this.value) || this.min,
              min: this.min, max: this.max, step: 1, style: SliderStyle.OutSet
            })
              .width('100%')
              .showSteps(true)
              .blockColor('#FFFFFF')
              .selectedColor('#4D6BFE')
              .onChange((value: number) => { this.value = Math.round(value).toString(); })
            Row() {
              Text(`${this.min}`).fontSize(12).fontColor('#99FFFFFF')
              Blank()
              Text(`${this.max}`).fontSize(12).fontColor('#99FFFFFF')
            }.width('100%')
          }
          .width('100%')
          .padding(14)
          .borderRadius(16)
          .backgroundColor('#1AFFFFFF')
        } else {
          TextInput({ text: this.value, placeholder: '请输入整数' })
            .type(InputType.Number)
            .height(48)
            .fontSize(16)
            .fontColor(Color.White)
            .caretColor('#4D6BFE')
            .placeholderColor('#66FFFFFF')
            .backgroundColor('#1AFFFFFF')
            .borderRadius(16)
            .onChange((value: string) => { this.value = value; })
        }
        if (this.status.length > 0) {
          Text(this.status).fontSize(13).fontColor('#99FFFFFF').width('100%')
        }
        Row({ space: 12 }) {
          this.actionButton('取消', false, this.onCancel)
          this.actionButton('保存', true, (): void => { this.onCommit(this.value); })
        }.width('100%')
      }
      .width('100%')
      .padding(24)

      Row()
        .width('58%')
        .height(1)
        .linearGradient({
          direction: GradientDirection.Right,
          colors: [['#00FFFFFF', 0], ['#80FFFFFF', 0.5], ['#00FFFFFF', 1]]
        })
    }
    .width('86%')
    .constraintSize({ maxWidth: 520 })
    .borderRadius(32)
    .backgroundColor('#8017191E')
    .backdropBlur(20)
    .border({ width: 0.5, color: '#4DFFFFFF' })
    .shadow({ radius: 28, color: '#66000000', offsetY: 10 })
    .scale({ x: this.dialogScale, y: this.dialogScale })
    .opacity(this.dialogOpacity)
  }
}
