# Design Tokens

| 语义 | Light | Dark |
|---|---|---|
| background | #F7F8F5 | #141815 |
| surface | #FFFFFF | #1D231F |
| surfaceSubtle | #EFF2EE | #272F29 |
| surfaceRaised | #FFFFFF | #303A33 |
| primary | #2F6B4F | #8CC8A5 |
| primarySoft/selected | #E4EFE8 | #293F32 |
| border | #E0E5DF | #353E38 |
| textPrimary | #19221D | #E9EEE9 |
| textSecondary | #56635B | #B5C0B7 |
| textMuted | #67736B | #9BA99F |
| urgent | #B95019 | #F1A56D |
| danger | #B83A3A | #F18D8D |
| information | #4269A0 | #93B5EA |

- [x] success/moneyPositive沿用正向绿色；moneyNegative=danger，moneyOutstanding=warning；非仅颜色编码。
- [x] 间距4/8/12/16/20/24/32/48，圆角6/8/12/16，弹窗20、手机抽屉24。
- [x] 导航64，二级208，列表初始380；最终响应式/拖动宽度见布局规范。
- [x] motion fast100/normal180/slow300毫秒；`FlyMotion.duration(context)`在disableAnimations时返回0，不增加业务延迟。
- [x] Calm浅深主题7组前景/背景对比度均达到4.5，自动测试已通过；其他旧调色板不宣称均符合Calm色表。
