import {ui} from './ui-language.js';
const zh = navigator.language.startsWith('zh');
const strings = {
 'Chat title detected. Confirm identity through manual import before saving.':'已识别聊天标题；身份尚未确认，保存前请使用手动导入核对。',
 'The registered Native Host is too old. Use the Fly component upgrade tool.':'当前注册的浏览器桥接版本过旧，请使用 Fly 配套组件升级入口。',
 'The running Fly Service lacks this capability. Save work and use the complete new Fly package.':'正在运行的 Fly 后台缺少此功能，请保存工作后使用完整新版。',
 'Fly returned an invalid response. Recheck the connection; see component diagnostics.':'Fly 响应校验失败，请重新检测连接或查看组件诊断。',

 'Bound to Fly customer':'已关联 Fly 客户','No customer is bound.':'尚未关联客户。','Name':'名称','Company':'公司','Country':'国家','Category':'级别','Status':'状态','Priority':'优先级','Last follow-up':'最近跟进','Next follow-up':'下次跟进','Next action':'下一步',
 'Verify the account and contact yourself. Chat titles alone never establish identity.':'请人工核对账号和联系人，聊天标题不能单独证明身份。',
 'Review and crop in Fly before saving.':'请在 Fly 中预览、裁剪并确认保存。',
 'Click the Fly toolbar icon on the page and retry the screenshot.':'请在目标网页点击工具栏 Fly 图标，再重试截图。',
 'Could not open Fly.':'无法打开 Fly。',
 'Screenshot & save locally / 截图并保存到本机':'截图并保存到本机',

 'Linked channels':'已关联渠道',

 'Manual identity & import · 手动身份与导入':'手动身份与导入','Platform / 平台':'平台','Use manual import / 使用手动导入':'使用手动导入','Return to current page / 返回当前网页':'返回当前网页',
 'For unsupported pages or exported chats. Confirm the platform account and contact yourself; this does not identify the live page.':'用于未兼容页面或导出的聊天。请人工核对平台账号和联系人，此模式不表示已识别真实网页。',
 'Your verified platform account':'你已核对的平台账号','Verified contact / thread identifier':'已核对的联系人或会话标识','International phone number':'国际号码',
 'Manually verified account / thread identifier':'人工核对的公开账号或会话标识','Confirm the platform account and contact identifier manually.':'请人工核对当前平台账号及联系人标识，不能仅凭显示名称匹配。',
 'Enter two valid international phone numbers.':'请输入两个有效国际号码。','Enter your verified account and contact identifiers (up to 200 characters).':'请输入已核对的账号和联系人标识（各不超过200字）。',
 'Upgrade Fly Service to 1.7.0 for this platform.':'此平台需升级至Fly Service 1.7.0。',
 'Manual imported conversation':'手动导入会话','Manual mode: verify account and contact, then bind a customer before importing.':'手动模式：先核对账号及联系人，并绑定客户，然后导入。',

 'Files':'文件','Current chat':'当前聊天','Website connections':'网站连接','Connect a chat':'连接聊天','Confirm identity':'确认身份','Local first · manual control':'本地优先 · 由你控制','Refresh connection':'刷新连接','Fly connected':'Fly已连接','Fly Service setup':'Fly服务连接','The chat could not be detected.':'尚未识别聊天','Manual reply studio · 手动草稿':'手动回复草稿','Customer actions · 客户行动':'客户行动','Collect a business lead · 收集客户':'收集客户','Open workspace':'打开工作台','Open side panel':'打开侧边栏','Refresh':'刷新','Files for your next conversation':'让资料随沟通而来',
 'Analysis':'分析','Reply':'回复','Memory':'记忆','Customer':'客户','Current conversation':'当前会话','Current chat':'当前聊天',
 'Customer binding':'客户关联','Your WhatsApp account number':'您的 WhatsApp 账号国际号码','Contact’s international number':'联系人的国际号码',
 'Confirm both numbers. Chat titles alone never establish identity.':'请人工核对双方号码，不能仅凭聊天名称识别客户。',
 'Confirm identity':'确认会话身份','Unbind customer':'解除客户关联','Search Fly customers':'搜索已有客户','Search':'搜索',
 'Check current chat':'检查当前会话','Pair with Fly Desktop':'与 Fly 桌面配对','Refresh connection':'刷新连接',
 'Confirm the account and customer in the Customer tab.':'请在“客户”页确认账号、联系人及客户关联。',
 'History & capture · 历史补录':'聊天采集与历史补录','Range / 范围':'本次采集范围','Paste selected messages / 粘贴聊天':'粘贴您选择的聊天',
 'Selected text':'选择的网页文字','Rendered messages':'当前已渲染消息','Preview pasted':'预览粘贴内容',
 'Official text export or JSON / 导入':'导入有权处理的官方文字导出或 JSON','My export sender name (optional)':'导出文件中我的名称（选填）',
 'Only user-authorized content. No automatic scrolling or attachment downloads. Unknown times and senders stay unknown.':'仅处理您授权的内容，不自动滚动或下载附件；无法确认的时间、方向和发送者保持未知。',
 'Save selected locally':'确认保存至本机','Stop':'停止','Clear':'清空','Next best move':'洞察与下一步',
 'Load configured models':'加载已配置模型','Use customer memory · 使用记忆':'使用客户记忆','Explicit reanalysis':'明确重新分析',
 'Preview analysis / 预览':'预览分析范围','Saved analysis / 本机历史':'查看已有分析','Outgoing data / 发送内容':'本次发送的完整内容',
 'Confirm this batch · 确认本批':'确认分析这一批','Cancel AI job':'取消 AI 作业','Local history controls / 本地记录管理':'本地聊天记录管理',
 'Also delete derived memory / 清理派生记忆':'同时删除聊天派生的记忆','Delete this local conversation':'删除此会话的本地记录',
 'Reply studio · 回复':'商务回复草稿','Copy draft / 复制':'复制草稿','Customer memory · 客户记忆':'客户长期记忆',
 'Proposals need your review. Confirmed facts are never silently overwritten.':'模型只提出候选记忆，需要您审核；不会静默覆盖已确认事实。',
 'Refresh memory / 刷新':'刷新记忆','Connected to Fly Service.':'已连接 Fly Service。','Browser profile is ready to pair.':'浏览器尚未配对。',
 'The Fly Native Host disconnected.':'本地浏览器桥接已断开。','Install the Fly Native Host for this extension.':'请安装与扩展匹配的 Native Host。',
 'Open Local Service settings in Fly Desktop and enable browser discovery.':'请在桌面“后台服务”设置启用当前目录的浏览器连接。',
 'Update Fly Service and the Fly Native Host to compatible versions.':'请检查并更新配套的 Service 和 Native Host。',
 'In Fly Desktop, open Local Service and approve the matching pairing code.':'请在桌面“后台服务”核对配对码并授权。',
 'Click the Fly icon in Chrome’s toolbar on this WhatsApp tab to grant access.':'请在当前 WhatsApp 标签页点击 Chrome 工具栏的 Fly 图标，授予页面临时访问权限。',
 'Open a conversation in WhatsApp Web.':'请先打开一个 WhatsApp 聊天。','Switch to WhatsApp Web to open a chat in Fly.':'请切换到 WhatsApp Web。',
 'Confirm both phone numbers to look up this chat’s saved binding.':'请到客户页核对账号与联系人的国际号码，再恢复或建立客户关联。',
 'The active tab changed. Check the current chat again.':'当前标签页或会话已变化，请重新确认。',
 'Enable customer and chat binding permissions in Fly Desktop.':'请在桌面端授予客户和聊天关联权限。',
 'Pair the browser with Fly Desktop first.':'请先与 Fly 桌面配对。',
};
export function translate(text) {return zh ? strings[text]??ui(text) : ui(text);}
export function localizeCopilot() {
 document.documentElement.lang=zh?'zh-CN':'en';
 const walk=document.createTreeWalker(document.body,NodeFilter.SHOW_TEXT);
 let node;while((node=walk.nextNode())) {const s=node.nodeValue.trim();if(strings[s]||(/ \/ | · /.test(s)&&/[\u3400-\u9fff]/.test(s)))node.nodeValue=node.nodeValue.replace(s,translate(s));}
}
