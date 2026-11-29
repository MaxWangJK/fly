# Design Tokens · UI 2.0

默认Jade & Ink色表。历史Calm验收保留在P1.5报告；其他旧palette不宣称与此表相同。

|语义|Light|Dark|
|---|---|---|
|background|#F5F5F0|#151B18|
|surface|#FFFFFF|#202824|
|surfaceSubtle|#EDF0EA|#29342E|
|navigation|#202824|#101713|
|primary|#183B32|#BBDCC8|
|selected|#E2EAE1|#2E4538|
|border|#DDE4DC|#39473D|
|textPrimary|#1C2420|#EFF3EF|
|textSecondary|#626D66|#B2C0B5|
|danger|#B65B42|#E49A86|
|warning|#A75B25|#DCC18A|
|jade/onJade|#BBDCC8 / #183B32|#BBDCC8 / #183B32|
|amber/onAmber|#F3DFB2 / #59431E|#493D27 / #F3DFB2|

- [x] 间距4/8/12/16/20/24/32/48；Hero24、Dashboard20、详情16、导航胶囊32，常用按钮10。原控件小圆角仍按用途保留。
- [x] 业务正文14、手机客户名16/600、页面标题26；少量焦点数字38/56，金额tabularFigures。系统字体，不捆绑第三方字体资产。
- [x] 导航64；二级分类按宽度164/196或收起。客户/订单双栏55/45，列表目标最小480、任务400、详情380；不是旧380/560固定上限。
- [x] press100/selection200/detail170/expand240/drawer290毫秒，easeOutCubic；减少动态效果时为0，原自动保存450毫秒不因动画延迟。
- [x] 初始陶土色对白4.4825未达标，修为4.6011后保留4.5标准；默认主题文字/操作对比自动检查，不把颜色作为唯一状态。
- [ ] 原生屏幕色彩和辅助技术仍需真机确认。
