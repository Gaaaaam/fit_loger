# V2 第一阶段工程契约

## 基线状态

本文把 V2 第一阶段已经确认的产品规则转换为可实现的实体、状态、版本和验收契约。实现以现有数据库 schema version 4 为迁移起点，V2 增量迁移使用 schema version 5。

## 版本常量

- `schema_version`：5
- `context_pack_version`：`context-pack/v1`
- `metrics_version`：`metrics/v1`
- `review_schema_version`：`weekly-review/v1`
- `prompt_version`：`weekly-review-prompt/v1`
- `output_schema_version`：`weekly-review-output/v1`

Context Pack、证据、请求和复盘快照都保存生成时使用的版本。指标实现沿用现有趋势逻辑，V2 通过 `metrics_version` 固定口径。

## 关系实体

### 画像

`ai_profile` 保存当前有效的画像修订 ID。

`ai_profile_revision` 保存追加式修订，字段包括修订 ID、目标代码、目标补充文本、每周训练天数代码、单次时长代码、器械代码 JSON、器械补充文本、创建时间、生效时间和失效时间。

目标代码为 `muscle_gain`、`strength`、`muscle_and_strength`、`fitness_maintenance` 和 `other`。训练天数代码为 `1_2`、`3`、`4` 和 `5_plus`。时长代码为 `le_30`、`31_45`、`46_60` 和 `gt_60`。器械代码为 `bodyweight`、`dumbbell`、`barbell`、`machine`、`cable`、`cardio` 和 `other`。

### 个人记忆

`ai_memory_revision` 保存追加式记忆修订，字段包括记忆 ID、类型、值 JSON、来源、确认时间、生效时间、失效时间和当前状态。

记忆类型为 `goal`、`preference`、`constraint` 和 `pain_limit`。第一阶段来源只允许 `user_input`。状态为 `active`、`expired` 和 `superseded`。

### 训练后反馈

`ai_workout_feedback` 以训练日期建立唯一记录，字段包括训练日期、难度代码、精力代码、疼痛 JSON、备注、创建时间和更新时间。重复提交更新当天记录。

难度代码为 `very_easy`、`easy`、`moderate`、`hard` 和 `very_hard`。精力代码为 `very_low`、`low`、`normal`、`high` 和 `very_high`。难度和精力都允许为空表示跳过。

疼痛 JSON 包含状态、部位、程度、触发、持续和补充文本。状态为 `none`、`reported` 和 `skipped`。部位为肩、肘、腕、胸、背、腰、髋、膝、踝和其他。程度为轻、中、重。触发为静息、特定动作、一般活动和无法判断。持续为短暂、当日、多日和持续。

### Provider 和同意

`ai_provider_config` 保存 provider、HTTPS 地址、模型、API Key 凭据别名、能力测试状态、最后测试时间和更新时间。API Key 只存在系统安全凭据。

`ai_consent` 保存总同意版本和同意时间。`ai_data_permission` 保存五类数据的启用状态，类别为画像偏好、训练指标、身体指标、难度/精力/疼痛反馈和长期记忆。

### Context Pack 和证据

`ai_context_pack` 保存 Context Pack 的 ID、报告起止日期、比较起止日期、画像修订 ID、状态、Context Pack 版本、指标版本、不可变 JSON 快照和时间戳。

Context Pack 状态为 `draft`、`pending_send`、`invalidated` 和 `sent`。

`ai_evidence` 保存证据 ID、Context Pack ID、指标键、日期范围、原始值 JSON、摘要值 JSON、公式版本和序号。证据 ID 由 Context Pack 版本、指标键、日期范围和序号稳定生成。

### 请求、复盘和建议

`ai_request` 保存请求 ID、Context Pack ID、Provider 配置 ID、请求状态、错误分类、脱敏错误信息、模型、Prompt 版本、输出 Schema 版本、指标版本、开始时间、结束时间和手动重试次数。

请求状态为 `pending`、`sending`、`succeeded` 和 `failed`。错误分类为 `network`、`auth`、`rate_limit`、`context_limit`、`schema_validation`、`storage` 和 `unknown`。

`ai_review` 保存复盘 ID、Context Pack ID、请求 ID、状态、结构化复盘 JSON、Provider、模型、Prompt 版本、输出 Schema 版本、指标版本和创建时间。复盘状态为 `available` 和 `deleted`。删除复盘时在同一事务中删除复盘、证据、建议、问题回答和请求关联。数据库中完成物理删除后不保留删除状态行。

`ai_recommendation` 保存建议 ID、复盘 ID、文本、证据 ID JSON、适用范围、状态、用户备注、创建时间和更新时间。状态为 `accepted`、`ignored` 和 `modification_requested`。

`ai_review_question` 保存问题 ID、复盘 ID、问题文本、用户回答、创建时间和更新时间。用户补充回答进入下一次 Context Pack。

## 删除和引用规则

- 删除画像或记忆时物理删除源修订记录。
- Context Pack 和复盘快照保留生成时的嵌入式原始 JSON。
- Context Pack 和复盘到源画像、记忆修订的外键允许为空。
- 删除复盘时级联删除该复盘的证据、建议、问题回答和请求关联。
- 删除 Provider 配置时删除凭据别名和本地配置，训练记录、Context Pack 和复盘快照保留 Provider 与模型文字信息。
- JSON 导出包含非敏感 V2 数据，不包含 API Key。

## 指标和数据充分度

- 已完成且非热身组计入正式组。
- 力量训练量按重量乘次数计算。
- 有氧单独统计，不与力量训练量相加。
- e1RM 和动作趋势沿用现有趋势逻辑，无法计算时保存为空。
- 无记录时显示空状态。
- 只有 1 次已完成训练时显示单次事实和有限观察。
- 至少 2 次已完成训练后才显示 7 天趋势和比较结论。
- 报告窗口为设备本地今天及前 6 天，比较窗口为此前 28 天，两个窗口不重叠。

## Provider 约束

- 第一阶段只接入 DeepSeek OpenAI 兼容接口。
- 默认 Base URL 为 `https://api.deepseek.com`，请求路径为 `/chat/completions`。
- 默认使用 `deepseek-flash` 模型，用户可以在能力测试通过后切换到 `deepseek-v4-pro`。
- 请求使用单次结构化 JSON，不做流式输出。
- 连接超时 10 秒，请求超时 30 秒。
- 失败保存请求和 Context Pack 快照，只允许用户手动重试。
- 结构化响应使用版本化 JSON Schema 严格校验，未知字段、未知动作 ID、未知日期、非法枚举、超范围数字和缺失证据引用都会导致校验失败。

## HarmonyOS 实现约束

- `module.json5` 声明 `ohos.permission.INTERNET`。
- 网络请求使用 `@kit.NetworkKit` 的 `http.createHttp()`，每个请求独立创建并在完成后销毁。连接超时和读取超时分别设置为 10 秒和 30 秒。
- API Key 使用 `@kit.UniversalKeystoreKit` 的 HUKS 别名保存和删除，关系库只保存凭据别名。
- 只接受 HTTPS Provider 地址。HTTP 地址在配置校验阶段拒绝。

## 第一阶段验收 Fixture

固定 Fixture 至少覆盖以下场景：

- 无训练记录
- 只有一次已完成训练
- 两次以上已完成训练
- 力量训练和有氧训练并存
- 无疼痛、跳过疼痛和结构化疼痛
- 修改或删除记忆后旧 Context Pack 作废
- 合法结构化响应
- 缺字段、未知字段、未知动作、未知日期、无证据引用和超范围数字
- 网络、鉴权、限流、上下文超限、结构化校验和存储错误

Fixture 校验使用本地自动化检查。页面、数据库迁移、系统凭据、网络超时和导出删除流程使用真实 HarmonyOS 设备手测。
