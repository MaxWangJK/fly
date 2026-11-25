# 语音识别、商务翻译与TTS设计

## 当前实现（2026-11-25）

- [x] 翻译/润色/视觉/ASR/TTS共用AiProvider/AiRequest任务及能力模型，未创建空服务进程。商务Prompt保留数字/条款，结果仍需用户审核。
- [x] Qwen原生短文件ASR和OpenAI gpt-transcribe multipart；WAV/MP3格式/时长检查、中文/英文/自动选项，修正版另存、保留原job。
- [x] Qwen原生非实时TTS（授权临时存储后安全下载）；OpenAI现行协议单次文字合成，不接麦克风/通话/工具/历史。两者本机WAV均标AI合成，可导出供系统播放器播放。
- [x] 没有后台录音、麦克风监听、输入监听、实时通话或本地模型下载。
- [ ] 独立TTS播放器、录音、真实效果/账单及Mac未验证。OpenAI使用Realtime仅是单次合成的底层协议，不是实时通话功能。见[核查](AI_PROVIDER_REFERENCE.md)、[阶段报告](P0_STAGE_02_REPORT.md)。下方为初始目标设计。

日期：2026-11-24。**当前没有已交付的ASR/翻译/TTS模块**；复用媒体导入、权限通道、Provider配置和文件管理，不把视频播放当语音识别。本轮只设计契约，不训练模型、不下载语音模型或接收费API。

## 统一契约（后续Dart模型与跨端JSON共用语义）

```dart
abstract interface class SpeechRecognitionProvider {
  Future<SpeechCapabilities> capabilities();
  Stream<RecognitionEvent> recognize(AudioRequest request, Cancellation cancel);
}
abstract interface class TranslationProvider {
  Future<TranslationResult> translate(TranslationRequest request, Cancellation cancel);
}
abstract interface class TextToSpeechProvider {
  Future<List<VoiceDescriptor>> voices();
  Stream<SynthesisEvent> synthesize(SynthesisRequest request, Cancellation cancel);
}
```

接口是设计，不是可以直接调用的现有API。

| 模型 | 必要字段 | 规则 |
| --- | --- | --- |
| AudioRequest | audioRef/临时捕获handle、codec/sampleRate/channels、locale、时间范围、purpose、consentId、networkPolicy | 浏览器/手机不得给Service任意绝对路径；默认不保存原音频 |
| SpeechCapabilities | locales、partial、timestamps、onDeviceAvailable、requiresNetwork、limits | capability不可凭厂商名猜测，离线可用性按设备/语言检测 |
| RecognitionEvent | jobId、seq、partial/final、text、start/end、可选置信度、language、error | partial替换同segment，final才作为候选文本；不默认提交业务 |
| TranslationRequest | sourceText、源/目标BCP47语言、客户授权引用、术语表版本、tone、用途、是否润色、budget | 标准翻译与商务改写分开，原文保留，数字/货号/单位/PI号可保护 |
| TranslationResult | 原文hash、译文、language、术语引用、歧义提示、provider/model版本、usage | 同AI结果持久化/指纹复用，不能只缓存最后文本 |
| SynthesisRequest | text、locale、voiceId、rate/pitch、outputFormat、consent、networkPolicy | 读取客户正文同样需要出站授权，不能后台自动朗读隐私 |
| SynthesisEvent | audioChunk/ref、format、sampleRate、timepoint、completion/error | 取消停止播放和生成，临时缓存有期限 |

## 平台策略

- [ ] Windows桌面：先按住说话/显式麦克风开关，评估系统识别API与BYOK成熟ASR服务；系统不可用明确提示，不能承诺任意语言离线。TTS评估系统已安装voice，远程需另授权。
- [ ] macOS/iOS主程序：用系统Speech/AVAudioEngine等适配、TTS用AVSpeechSynthesizer；权限描述、音频中断/蓝牙/后台、locale与on-device支持在真实设备测，Windows无法代验。
- [ ] Android：SpeechRecognizer与系统TTS优先，检查RecognitionService可用、RECORD_AUDIO和生命周期；系统识别可能走网络，不把“系统原生”标成默认离线/免费/永不出站。
- [ ] Android输入法可在用户明确点击并授权后录音，录音状态可见，取消/切App立即停止；输入法不能读取其他App聊天页面/后台全部输入，不使用无障碍服务。
- [ ] iOS键盘扩展不直接使用麦克风；语音依靠系统听写或切到Fly主程序。用户主动传递文本、选择客户、选择建议再插入；安全输入框/不允许扩展的App要有可用性提示，不尝试绕过限制。
- [ ] Share接收扩展只暂存用户分享的内容，主程序确认归属客户/用途再分析；Files提供器只提供用户授权文件，不由键盘全盘枚举文件。

Apple明确说明自定义键盘不具备麦克风访问；Android SpeechRecognizer对识别服务/权限和资源释放有要求。依据：[Apple自定义键盘](https://developer.apple.com/library/archive/documentation/General/Conceptual/ExtensibilityPG/CustomKeyboard.html)、[Android SpeechRecognizer](https://developer.android.com/reference/android/speech/SpeechRecognizer)、[Android TTS](https://developer.android.com/reference/android/speech/tts/TextToSpeech)、[Apple Speech](https://developer.apple.com/documentation/speech)、[AVSpeechSynthesizer](https://developer.apple.com/documentation/avfaudio/avspeechsynthesizer)。实施时再核目标系统版本细节。

## 商务翻译/润色

- [ ] 产品名、尺寸、金额币种、交期、数量、贸易术语等提供术语表/保护词，原文与译文并排；改写不能无提示改变承诺条件。
- [ ] 用户选择“直译/自然商务/英语润色”和语气；默认只发本段文字，可选附少量经授权客户背景，不能为了语气读取全客户历史。
- [ ] 翻译模型输出仍是不可信文本。保存result和来源版本，复制/插入不等于发送；不自动提交报价、聊天或邮件。
- [ ] 复用键：原文hash、语言对、tone、术语表版本、Provider/model、客户上下文版本/权限；同原文不同客户或商业条款不能错误共用。
- [ ] 离线翻译后期单独评估模型授权/大小/效果，不能在无网络时静默改用未经允许的云服务。

## 音频/隐私/失败处理

- [ ] 采集→局部预处理→Provider→final候选→用户编辑/确认→业务命令。默认不保留录音，选择保留时作为普通受控附件并纳入用户备份政策。
- [ ] 本地重采样/转码放worker，校验MIME/真实编码/时长/总量，长音频分段；不能把既有视频播放依赖当所有格式的转码实现。
- [ ] 请求前显示系统识别/远程Provider、将发送音频或文本、用途与费用；OS后台识别服务的数据条款和平台权限独立于Fly服务器政策。
- [ ] 统一错误：permission_denied、not_available、language_unsupported、device_busy、no_speech、network、quota、cancelled；保留已编辑文字，不让partial覆盖用户手动修改。
- [ ] 用量上限、超时、暂停、麦克风争用、蓝牙切换、来电/锁屏、应用后台、插件断连统一取消/释放，不持续录音或轮询。

## 可选离线引擎与许可

- [ ] 后期评估sherpa-onnx运行时（[Apache2.0 LICENSE](https://github.com/k2-fsa/sherpa-onnx/blob/master/LICENSE)）和whisper.cpp（[MIT LICENSE](https://github.com/ggml-org/whisper.cpp/blob/master/LICENSE)）。仅调研，不在本轮捆绑。
- [ ] 代码许可证不覆盖模型权重、voice、词典和训练语料；每个模型单独记录来源、版本、许可、地域/商用条件、再分发要求和hash。
- [ ] 测量离线语言准确率、首次加载、常驻内存、热量/耗电、文件体积、CPU架构覆盖；达到用户设备预算后才进入可选下载页，不默认下载数GB模型。

## 实施与验收

- [ ] P0：仅定义能力/请求/事件/错误/权限契约及Fake实现，校验JSON兼容性与取消语义。
- [ ] P1：桌面一个系统或API识别Provider+一个翻译Provider+系统TTS，做完整按住说话→编辑→确认工作流；原有输入连续性回归必须通过。
- [ ] P2：Android/iOS主程序、分享和键盘分别集成，不用桌面测试冒充原生权限验收。
- [ ] 自动测试：partial/final合并、用户编辑不被覆写、权限拒绝、网络超时/取消、数字/单位保护、缓存失效、日志脱敏和不自动发送。
- [ ] 真机矩阵：各目标系统语言、离线/在线、蓝牙/来电/后台、系统服务缺失、禁止键盘的App、安全文本框、录音指示与退出后资源释放；真实费用API单独授权测试。
