# AI 官方接口核查记录

核查日期：2026-11-25（Asia/Shanghai）。接口表来自官方文档；真实联调结果另外列于末尾，不能将文档核查等同于全部账号验收。账号可用性、地区、限额与模型退役仍以服务商为准；没有把文档样例等同于账户可用模型。

## 本轮采用的接口

| 服务商 | 默认 Base URL | 本轮协议与模型 |
| --- | --- | --- |
| DeepSeek | `https://api.deepseek.com` | Chat Completions；`deepseek-flash`、`deepseek-v4-pro`，文本/流式/思考模式 |
| Qwen | `https://dashscope-intl.aliyuncs.com/compatible-mode/v1` | Chat Completions；`qwen-plus` 文本、`qwen3-vl-plus` 文本与图片 |
| Qwen ASR | 同一域名的 `/api/v1/services/aigc/multimodal-generation/generation` | 原生协议 `qwen-audio-3.1-asr-flash`，短文件识别 |
| Qwen TTS | 同一域名的 `/api/v1/services/audio/tts/SpeechSynthesizer` | 原生协议 `qwen-audio-3.1-tts-next`，非实时生成 WAV |
| OpenAI | `https://api.openai.com/v1` | Responses；`gpt-6.2-sol` 默认、`gpt-6.2-astra` 可选，文本、图片、流式 |
| OpenAI ASR | `/v1/audio/transcriptions` | `gpt-transcribe`，multipart 文件转写 |
| OpenAI TTS | `/v1/realtime?model=gpt-realtime-2.1-mini` | 仅单次文字→PCM→本机WAV，无麦克风、通话或持续会话 |

全部使用 Bearer API Key、HTTPS 和证书验证。模型 ID 在注册表和用户配置中，业务模块不按某个固定型号分支。模型列表接口仅验证网络/密钥及列举权限；不把列举成功标成全部模型生成成功。

## 官方来源与差异

- [x] DeepSeek：[模型与计费](https://api-docs.deepseek.com/quick_start/pricing/)、[思考模式](https://api-docs.deepseek.com/guides/thinking_mode/)。当前文档使用 Flash/Pro 名称，旧 chat/reasoner 没有作为本轮默认；思考模式不发送 Temperature。没有工具调用时不回传 reasoning_content，Fly 也不显示或存储它。注册能力刻意只覆盖已接入的协议能力，没有因为上游有工具/图片 API 就全部开放。
- [x] Qwen：[Chat 协议](https://www.alibabacloud.com/help/en/model-studio/qwen-api-via-openai-chat-completions)、[Base URL 与工作空间](https://docs.modelstudio.console.alibabacloud.com/en/model-studio/base-url)、[地区](https://www.alibabacloud.com/help/en/model-studio/regions)。地区密钥不能混用；支持完整工作空间专属域名，自定义后须重新确认，并使用该地址独立凭据。优先按 Base URL 总览核对地区，不直接照抄其他页面可能有误的地区示例。
- [x] Qwen 文件识别：[选型](https://www.alibabacloud.com/help/en/model-studio/non-realtime-speech-recognition-user-guide)、[原生 ASR](https://help.aliyun.com/en/model-studio/qwen-audio-asr-http-api)。3.1 使用原生 input_audio 和 language_hints；自动语言省略提示。不能把旧 Qwen-ASR 的兼容 Chat 请求套用到新原生模型。3.1 可返回 duration 与 tokens，实际缺失的指标仍为未知。
- [x] Qwen 合成：[非实时音频生成](https://help.aliyun.com/en/model-studio/audio-generation-api)。使用 text_prompt、WAV/24kHz/单声道、AIGC 标记；上游通过临时 URL 返回音频，需要额外知情授权。下载只接受 HTTPS 的指定服务商存储域，不向下载域携带 API Key，不跟随重定向。这里只用系统生成声音，不实现克隆音色。
- [x] OpenAI：[Responses 文本](https://developers.openai.com/api/docs/guides/text)、[流式事件](https://developers.openai.com/api/docs/guides/streaming-responses)、[Sol](https://developers.openai.com/api/docs/models/gpt-6.2-sol)、[Astra](https://developers.openai.com/api/docs/models/gpt-6.2-astra)。使用语义 SSE 事件，遍历所有 message/output_text，设置 `store:false`，不依赖 responseId/服务商会话状态。推理模型不发送未登记的 Temperature 或 none effort。
- [x] OpenAI：[文件转写](https://developers.openai.com/api/docs/guides/speech-to-text)、[数据保留](https://developers.openai.com/api/docs/guides/your-data)、[语音合成现状](https://developers.openai.com/api/docs/guides/text-to-speech)。当前推荐文件模型是 gpt-transcribe；旧转写与TTS HTTP模型已有退役安排，不作为默认。
- [x] OpenAI单次合成依据[当前模型](https://developers.openai.com/api/docs/models/gpt-realtime-2.1-mini)、[会话与独立上下文](https://developers.openai.com/api/docs/guides/realtime-conversations)、[连接](https://developers.openai.com/api/docs/guides/voice-websockets?voice-api=realtime)。只使用Realtime协议生成一次音频：无麦克风、VAD、工具或聊天历史，conversation:none，结束即关闭。模型ID可在URL中，Key仅在认证头；手动验证101握手并拒绝重定向，输出24kHz单声道PCM封装WAV。使用此协议不代表开发实时通话。`store:false`仅用于Responses，不能声称Realtime零保留；ChatGPT会员不等于API额度。

## 限制和费用

- [x] 本机保守限制：单附件 7 MiB、最多四个图片附件；音频仅 WAV PCM/float 与 MP3，解析实际格式和时长，最长五分钟。上游可有更严格的地区/模型限制。没有临时上传到 Fly 官网或第三方文件托管输入。
- [x] Token 上下文采用 UTF-8 字节数加消息开销的保守预算，输出按模型及本地上限校验；不声称实现了所有服务商的精确 tokenizer。
- [x] 实际用量优先上游 usage，缺失不填零；缓存、推理、图片、音频 token、时长和字符分开。价格由用户按官方账单配置，不能统一把音频按文本 token 收费。定价可能有地区、时间段、上下文长度或服务层级差异，单一费率只是用户选择的估算配置。
- [x] 错误区分认证、网络、超时、权限、限流、额度、模型、协议与长度。不自动重试生成、不自动转发其他服务商；未知结算请求可按本机请求 ID 查询。
- [x] DeepSeek用户授权实测：Flash非流式、多轮SSE、低强度思考SSE及Pro文本均成功；模型列表返回两个登记ID，实际输入482/输出35 Token（推理18已含输出），用量已落本地。无价格配置时费用保持未知。见[证据](verification/deepseek_live_20261125.json)。
- [ ] Qwen/OpenAI真实密钥、全部视觉/识别/合成、模型限额与准确账单未验证；DeepSeek真实限流/异常和Mac网络/Keychain/签名也未验证。

更新模型时先查官方退役公告和模型能力，再改注册表并复验协议；不得用营销名称自动推断 wire 参数、计费或账户授权。
