# 模型与能力注册

日期：2026-11-25。默认值依据[官方核查](AI_PROVIDER_REFERENCE.md)。DeepSeek两个登记模型的文本权限已用用户授权账户实测，Flash还验证低强度思考/多轮流式；其余模型/能力的真实权限未验证。

| 模型 | 文本/流式 | 思考控制 | 图片输入 | 文件识别 | 合成 |
| --- | --- | --- | --- | --- | --- |
| deepseek-flash / deepseek-v4-pro | 是 | thinking + effort | 本轮未登记 | 否 | 否 |
| qwen-plus | 是 | 本轮未开放 | 否 | 否 | 否 |
| qwen3-vl-plus | 是 | 本轮未开放 | 是 | 否 | 否 |
| qwen-audio-3.1-asr-flash | 否 | 否 | 否 | 原生 ASR | 否 |
| qwen-audio-3.1-tts-next | 否 | 否 | 否 | 否 | 原生非实时 |
| gpt-6.2-sol / gpt-6.2-astra | 是 | effort，无 none | 是 | 否 | 否 |
| gpt-transcribe | 否 | 否 | 否 | multipart ASR | 否 |
| gpt-realtime-2.1-mini | 本轮不开放对话 | 本轮不开放 | 否 | 否 | 单次文字合成WAV |

- [x] 手动模型需指定服务商、协议、能力、上下文/输出上限；未知能力默认不开放。手动登记是用户配置，不代表 Fly 验证了该模型。
- [x] 模型列表响应仅给出 ID，不据此推断语音/视觉/推理能力。
- [x] 支持查询的能力名称包含 structuredOutput、toolCalling，但没有执行工具或向 UI 暴露工具执行接口。
- [x] 参数按协议和模型生成；思考启用时不向 DeepSeek 发送 Temperature；OpenAI Responses 使用 max_output_tokens、reasoning 和非存储配置。上下文采用保守预算，上游仍可能拒绝模型/地区特有限制。
- [x] 模型上限与本机预算双重限制；默认输出2048、全局最大8192、输入总字符50000、超时120秒、并发2，可配置。
- [ ] 模型清单自动更新、自动价格更新和新型号自动升级未实现；避免未经用户同意更换发送目的地或计费条件。
