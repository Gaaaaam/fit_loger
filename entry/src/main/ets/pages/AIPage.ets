import { todayString } from '../common/DateUtil';
import { reviewWindow } from '../common/AIReviewLogic';
import { AIRepository } from '../db/AIRepository';

@Component
export struct AIPage {
  @State status: string = 'AI 默认关闭';
  @State consented: boolean = false;
  @State reportText: string = '';

  aboutToAppear(): void {
    AIRepository.hasConsent().then((value: boolean) => {
      this.consented = value;
      this.status = value ? '已同意本次数据范围' : 'AI 默认关闭';
    });
  }

  private async startDraft(): Promise<void> {
    const window: { reportStart: string; reportEnd: string; compareStart: string; compareEnd: string } = reviewWindow(todayString());
    try {
      const id: number = await AIRepository.createContextPack({ report_days: 7, compare_days: 28 });
      this.status = `已生成待发送 Context Pack #${id}`;
      this.reportText = `${window.reportStart} 至 ${window.reportEnd}，比较 ${window.compareStart} 至 ${window.compareEnd}`;
    } catch (err) {
      this.status = '本地保存失败，请稍后重试';
    }
  }

  private async toggleConsent(): Promise<void> {
    this.consented = !this.consented;
    await AIRepository.saveConsent(this.consented);
    this.status = this.consented ? '已同意本次数据范围' : 'AI 默认关闭';
  }

  build() {
    Scroll() {
      Column() {
        Row() {
          Text('AI 教练')
            .fontSize(26)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
            .layoutWeight(1)
          Text('第一阶段')
            .fontSize(12)
            .fontColor($r('app.color.text_secondary'))
        }
        .width('100%')
        .margin({ bottom: 16 })

        Column() {
          Text('周度复盘')
            .fontSize(18)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .width('100%')
          Text('基于训练事实、身体指标和训练后反馈生成解释性复盘。建议只用于事实解释、恢复和记录提示。')
            .fontSize(14)
            .fontColor($r('app.color.text_secondary'))
            .width('100%')
            .margin({ top: 8, bottom: 14 })
          Text(this.status)
            .fontSize(14)
            .fontColor($r('app.color.accent'))
            .width('100%')
        }
        .width('100%')
        .padding(16)
        .backgroundColor($r('app.color.card_bg'))
        .borderRadius(16)

        Column() {
          Text('发送范围')
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .width('100%')
          Text(this.reportText.length === 0 ? '点击生成后查看本次请求的日期范围和数据摘要。' : this.reportText)
            .fontSize(13)
            .fontColor($r('app.color.text_secondary'))
            .width('100%')
            .margin({ top: 8 })
          Row() {
            Text(this.consented ? '已同意' : '生成前需要明确同意')
              .fontSize(13)
              .fontColor($r('app.color.text_secondary'))
              .layoutWeight(1)
            Button(this.consented ? '取消同意' : '同意本次范围')
              .fontSize(13)
              .onClick(() => this.toggleConsent())
          }
          .width('100%')
          .margin({ top: 14 })
        }
        .width('100%')
        .padding(16)
        .backgroundColor($r('app.color.card_bg'))
        .borderRadius(16)
        .margin({ top: 14 })

        Button('生成待发送复盘')
          .width('100%')
          .height(48)
          .margin({ top: 16 })
          .enabled(this.consented)
          .onClick(() => this.startDraft())

        Text('Provider 配置、API Key 和结构化响应校验在设置页完成。网络失败时本地训练记录仍可正常使用。')
          .fontSize(12)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
          .margin({ top: 18 })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 28, bottom: 20 })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .backgroundColor($r('app.color.page_bg'))
  }
}
