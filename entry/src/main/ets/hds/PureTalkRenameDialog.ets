import { curves, KeyboardAvoidMode } from '@kit.ArkUI';

@CustomDialog
export struct PureTalkRenameDialog {
  controller?: CustomDialogController;
  title: string = '重命名';
  initial: string = '';
  onConfirm: (value: string) => void = (_value: string): void => {};
  @State private value: string = '';
  @State private dialogScale: number = 0.8;
  @State private dialogOpacity: number = 0;
  @State private maskOpacity: number = 0;

  aboutToAppear(): void {
    this.value = this.initial;
    this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE);
    setTimeout((): void => {
      this.getUIContext().animateTo({
        curve: curves.springMotion(0.42, 0.82),
        duration: 360
      }, (): void => {
        this.dialogScale = 1;
        this.dialogOpacity = 1;
        this.maskOpacity = 1;
      });
    }, 16);
  }

  private focusInput(): void {
    this.getUIContext().getFocusController().requestFocus('puretalk-rename-input');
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
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .backdropBlur(20)
        .opacity(this.maskOpacity)
        .onClick((): void => { this.controller?.close(); })
      Stack({ alignContent: Alignment.Top }) {
        Column({ space: 20 }) {
          Text(this.title)
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor(Color.White)
            .width('100%')
          TextInput({ text: this.value, placeholder: '请输入名称' })
            .id('puretalk-rename-input')
            .height(48)
            .fontSize(16)
            .fontColor(Color.White)
            .caretColor('#4D6BFE')
            .placeholderColor('#66FFFFFF')
            .backgroundColor('#1AFFFFFF')
            .borderRadius(16)
            .onChange((value: string) => { this.value = value; })
            .onAppear((): void => { setTimeout((): void => { this.focusInput(); }, 60); })
          Row({ space: 12 }) {
            this.actionButton('取消', false, (): void => { this.controller?.close(); })
            this.actionButton('确认', true, (): void => {
              const value = this.value.trim();
              if (value.length > 0) this.onConfirm(value);
              this.controller?.close();
            })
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
    .width('100%')
    .height('100%')
  }
}
