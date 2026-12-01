# DeepSeek 与 BYOK

## 接入定位

DeepSeek 作为第一阶段唯一接入的 provider。应用使用统一的 provider adapter，保留对其他 OpenAI 兼容模型的扩展能力。请求采用单次结构化 JSON，不做流式输出。AI 默认关闭，由用户手动发起生成。

## 用户配置

用户可以配置：

- provider 名称
- API Base URL
- 模型名称
- API Key

DeepSeek 预设提供 `https://api.deepseek.com` 的 OpenAI 兼容接口，周度复盘请求使用 `/chat/completions`。默认模型为 `deepseek-flash`，用户可以修改 HTTPS 地址和模型。自定义配置需要通过 provider 能力测试。周度复盘使用结构化 JSON 输出。通过能力测试后，用户可以切换到 `deepseek-v4-pro`。

## 基础功能

- 保存 provider 配置
- 测试连接
- 测试结构化输出
- 测试模型能力和上下文长度
- 查看当前连接状态
- 更换模型
- 删除本地 API Key
- 查看本次请求发送的数据范围

## 安全与隐私

- API Key 只写入 HarmonyOS 系统安全凭据，关系库只保存凭据别名和 Provider 配置。
- 普通设置只保存 provider、模型和地址等非敏感信息。
- API Key 不进入 JSON/CSV 训练数据导出。
- API Key 不进入日志、复盘快照、错误详情或请求预览。
- 应用不提供统一服务器代理，用户自行承担 provider 的 token 消耗。
- 训练记录在断网时继续可录入、查询和导出。
- provider 连接和结构化输出测试通过后，才允许在生成入口使用该 provider。

## 失败处理

连接失败、超时、限流、鉴权失败、模型返回格式错误时，界面显示明确原因并保留本地数据。连接超时为 10 秒，请求超时为 30 秒。应用同时保存请求记录、Context Pack 快照和失败原因，只在用户明确点击时重试，不做自动重试。

结构化输出使用版本化 JSON Schema，严格校验必填字段、枚举、长度、数值范围、证据引用和未知字段。校验失败时，结果进入错误状态，不直接写入复盘或训练计划。

Prompt、输出 Schema 和指标版本由 Provider adapter 固定管理，并写入请求记录和复盘快照。Provider adapter 统一处理 HTTPS、超时、限流、鉴权失败、上下文长度不足、结构化输出不支持和响应解析失败。错误统一转换为网络、鉴权、限流、上下文超限、结构化校验、存储和未知错误，错误日志必须脱敏。

## 验收标准

- DeepSeek 预设可以完成配置、连通性测试和结构化测试。
- 更换为通过最低兼容协议测试的其他 OpenAI 兼容 provider 时，周度复盘入口无需改变。
- API Key 不出现在日志、训练导出文件或复盘展示中。
- provider 不可用时，训练记录主流程无阻断。
- 只允许 HTTPS provider，且自定义 provider 需要通过模型能力和结构化输出测试。
