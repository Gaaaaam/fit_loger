import { AIRepository, ContextPackDraft } from '../db/AIRepository';
import { AIContextPack, AIDataPermissionKey, AIDataPermissions } from '../model/AIModels';

@Component
export struct AIPage {
  @State status: string = 'AI 默认关闭';
  @State consented: boolean = false;
  @State reportText: string = '';
  @State permissions: AIDataPermissions = new AIDataPermissions();
  @State busy: boolean = true;
  @State settingsReady: boolean = false;

  aboutToAppear(): void {
    this.loadSettings();
  }

  private async loadSettings(): Promise<void> {
    this.busy = true;
    this.settingsReady = false;
    try {
      this.permissions = await AIRepository.loadPermissions();
      this.consented = await AIRepository.hasConsent();
      this.status = this.consented ? '已开启 AI 数据使用' : 'AI 默认关闭';
      this.settingsReady = true;
    } catch (err) {
      this.status = '读取 AI 设置失败，请重试';
    } finally {
      this.busy = false;
    }
  }

  private async startDraft(): Promise<void> {
    if (this.busy || !this.consented) return;
    this.busy = true;
    try {
      const draft: ContextPackDraft = await AIRepository.createContextPack();
      const pack: AIContextPack = draft.pack;
      const lines: string[] = [`报告范围 ${pack.reportStart} 至 ${pack.reportEnd}`];
      if (pack.dataQuality === 'insufficient') {
        lines.push(this.permissions.trainingMetrics ? '报告范围内没有已完成训练' : '本次不包含训练指标');
      } else {
        lines.push(`训练 ${pack.facts.report_sessions} 天 · 力量正式组 ${pack.facts.report_work_sets} 组`);
        lines.push(`有氧 ${pack.facts.report_cardio_seconds} 秒`);
        if (pack.dataQuality === 'limited') lines.push('只有一次训练，比较数据不足');
        else lines.push(`比较范围 ${pack.compareStart} 至 ${pack.compareEnd}`);
      }
      if (pack.facts.body_latest_kg !== undefined) lines.push(`最近体重 ${pack.facts.body_latest_kg} kg`);
      if (pack.profile !== null) lines.push('已纳入训练画像');
      if (pack.feedback.length > 0) lines.push(`训练反馈 ${pack.feedback.length} 条`);
      if (pack.memories.length > 0) lines.push(`个人记忆 ${pack.memories.length} 条`);
      this.status = '复盘草稿已保存到本机';
      this.reportText = lines.join('\n');
    } catch (err) {
      this.status = '本地保存失败，请稍后重试';
    } finally {
      this.busy = false;
    }
  }

  private async toggleConsent(): Promise<void> {
    if (this.busy || !this.settingsReady) return;
    this.busy = true;
    const next: boolean = !this.consented;
    try {
      await AIRepository.saveConsent(next);
      this.consented = next;
      this.reportText = '';
      this.status = next ? '已开启 AI 数据使用' : 'AI 默认关闭，待发送草稿已作废';
    } catch (err) {
      this.status = '更新 AI 同意状态失败，请重试';
    } finally {
      this.busy = false;
    }
  }

  private async setPermission(key: AIDataPermissionKey, enabled: boolean): Promise<void> {
    if (this.busy || !this.settingsReady) return;
    this.busy = true;
    try {
      await AIRepository.savePermission(key, enabled);
      this.reportText = '';
      await this.loadSettings();
    } catch (err) {
      this.status = '更新数据范围失败，请重试';
    } finally {
      this.busy = false;
    }
  }

  private permissionEnabled(key: AIDataPermissionKey): boolean {
    if (key === 'profile') return this.permissions.profile;
    if (key === 'trainingMetrics') return this.permissions.trainingMetrics;
    if (key === 'bodyMetrics') return this.permissions.bodyMetrics;
    if (key === 'feedback') return this.permissions.feedback;
    return this.permissions.memories;
  }

  @Builder
  permissionRow(label: string, key: AIDataPermissionKey) {
    Row() {
      Text(label)
        .fontSize(13)
        .fontColor($r('app.color.text_secondary'))
        .layoutWeight(1)
      Button(this.permissionEnabled(key) ? '包含' : '排除')
        .fontSize(13)
        .enabled(!this.busy && this.settingsReady)
        .onClick(() => this.setPermission(key, !this.permissionEnabled(key)))
    }
    .width('100%')
    .margin({ top: 8 })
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
          Text('复盘数据范围')
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .width('100%')
          Text(this.reportText.length === 0 ? '选择可用于复盘的数据。生成草稿后可以查看日期范围和摘要。' : this.reportText)
            .fontSize(13)
            .fontColor($r('app.color.text_secondary'))
            .width('100%')
            .margin({ top: 8 })
          this.permissionRow('训练画像', 'profile')
          this.permissionRow('训练指标', 'trainingMetrics')
          this.permissionRow('身体指标', 'bodyMetrics')
          this.permissionRow('训练反馈', 'feedback')
          this.permissionRow('个人记忆', 'memories')
          if (this.settingsReady) {
            Button(this.consented ? '撤回同意' : '同意使用所选数据')
              .fontSize(13)
              .enabled(!this.busy)
              .margin({ top: 14 })
              .onClick(() => this.toggleConsent())
          } else if (!this.busy) {
            Button('重试读取设置')
              .fontSize(13)
              .margin({ top: 14 })
              .onClick(() => this.loadSettings())
          }
        }
        .width('100%')
        .padding(16)
        .backgroundColor($r('app.color.card_bg'))
        .borderRadius(16)
        .margin({ top: 14 })

        Button('生成本地复盘草稿')
          .width('100%')
          .height(48)
          .margin({ top: 16 })
          .enabled(this.consented && this.settingsReady && !this.busy)
          .onClick(() => this.startDraft())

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
