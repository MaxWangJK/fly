"""Index actual Flutter captures for offline review; no application data access."""
from pathlib import Path
import hashlib
import html
import json

root = Path(__file__).resolve().parents[1]
shots = root / 'docs/ui/screenshots/redesign-20261206'
names = {
    'dashboard': '首页', 'dashboard-hover': '首页悬停',
    'customers': '客户工作区', 'customer-detail': '客户详情',
    'customer-timeline': '跟进时间线', 'new-customer-dialog': '新建客户',
    'new-order-dialog': '新建订单', 'orders': '订单工作区',
    'order-detail': '订单详情', 'financial-ledger': '订单财务',
    'tasks': '任务工作区', 'task-detail': '任务详情', 'matrix': '四象限',
    'calendar': '日历', 'files': '文件', 'files-root': '我的文件根目录',
    'file-batch-selection': '文件批量操作', 'file-context-menu': '文件右键菜单',
    'file-settings': '文件设置', 'file-actions': '手机文件长按',
    'file-gallery': '手机文件相册', 'review': '复盘入口', 'settings': '设置',
    'dashboard-customers-drawer': '首页跟进队列',
    'dashboard-tasks-drawer': '首页任务队列', 'me': '我的',
    'quick-capture': '既有快捷录入弹框（入口仍隐藏）',
    'memory-management-synthetic-source': '记忆管理（合成来源）',
    'ai-assistant-service-unavailable': '既有 AI 助手离线状态',
}
entries = []
cards = []
for image in sorted(shots.glob('*/*.png')):
    mode = image.parent.name
    relative = image.relative_to(root / 'docs/ui').as_posix()
    caption = names.get(image.stem, image.stem)
    entries.append({'path': image.relative_to(root).as_posix(),
                    'sha256': hashlib.sha256(image.read_bytes()).hexdigest(),
                    'bytes': image.stat().st_size})
    cards.append(f'<article data-mode="{mode}"><a href="{relative}" target="_blank"><img loading="lazy" src="{relative}" alt="{html.escape(caption)}"></a><h2>{html.escape(caption)}</h2><p>{mode}</p></article>')
page = '''<!doctype html><html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Fly UI 改造预览</title>
<style>body{margin:0;background:#f4f6f8;color:#202c36;font-family:system-ui,"Microsoft YaHei UI",sans-serif}header{padding:36px 5vw 24px}h1{font-size:30px;margin:0 0 12px}p{color:#5f6f78;line-height:1.6}nav{display:flex;flex-wrap:wrap;gap:8px}button{border:1px solid #d7e1e6;background:white;color:#23685d;padding:10px 16px;border-radius:10px;cursor:pointer}button[aria-pressed=true]{background:#23685d;color:white}main{padding:0 5vw 40px;display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,440px),1fr));gap:24px}article{background:white;border:1px solid #e1e7eb;border-radius:16px;overflow:hidden}img{display:block;width:100%;height:330px;object-fit:contain;background:#edf2f4}h2{font-size:17px;margin:18px 20px 4px}article p{font-size:13px;margin:0 20px 18px}a{color:#23685d}article[hidden]{display:none}</style>
<header><h1>Fly 全面 UI 改造预览</h1><p>2026-12-06。以下图片来自隔离演示数据库的真实 Flutter 渲染，不含生产客户资料。点击图片查看原图；手机截图不代表真机验收。<br><a href="../UI_REDESIGN_20261206_REPORT.md">改造及验收报告</a>　<a href="screenshots/polish-20261205/desktop-light/dashboard.png">旧版首页</a>　<a href="screenshots/polish-20261205/desktop-light/customers.png">旧版客户</a></p><nav>'''
for mode, label in [('desktop-light','桌面浅色'),('desktop-dark','桌面深色'),('phone-light','手机浅色'),('phone-dark','手机深色'),('all','全部')]:
    page += f'<button data-filter="{mode}" aria-pressed="{str(mode == "desktop-light").lower()}">{label}</button>'
page += '</nav></header><main>' + ''.join(cards) + '''</main><script>function apply(mode){document.querySelectorAll('article').forEach(a=>a.hidden=mode!=='all'&&a.dataset.mode!==mode);document.querySelectorAll('button').forEach(b=>b.setAttribute('aria-pressed',b.dataset.filter===mode))}document.querySelectorAll('button').forEach(b=>b.onclick=()=>apply(b.dataset.filter));apply('desktop-light')</script></html>'''
(root / 'docs/ui/REDESIGN_PREVIEW.html').write_text(page, encoding='utf-8')
(root / 'docs/verification/ui_redesign_20261206_screenshots.json').write_text(json.dumps({'source': 'isolated Flutter capture', 'count': len(entries), 'entries': entries}, indent=2), encoding='utf-8')
print(f'Indexed {len(entries)} actual captured images.')
