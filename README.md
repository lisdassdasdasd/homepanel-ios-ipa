# homepanel-ios-ipa
家里 家庭门户 iOS 客户端（未签名 ipa 构建）

## v2.1（2027-01-01）
- 新增「Mac 电源」卡片：显式 MacBook Pro 在线/离线状态、局域网 IP、SSH 就绪暗记，并带唤醒 / 睡眠 / 重启三个按钮（睡眠与重启有二次确认）。
- 数据源：家里 NAS 上的 macpower 服务（:8777），内置 token；先试局域网 `http://10.10.10.8:8777`，不通自动回退 Tailscale `http://100.69.189.21:8777`，成功后记住可用基址。
- 卡片每 5 秒自动刷新状态；唤醒接口最长等 95 秒（打魔术包 + 等开机）。
- 构建：本版源码包为 http://47.250.143.142/uploads/ios-src-v21.zip（含 ios/MacPower.swift）。

## v2.0（2027-01-01）
- 新增「代理」卡片：内核状态、当前节点、延迟、出口 IP/地区/ASN、节点列表与一键测速，可在手机上切换节点与分流模式（规则/全局/直连）。
- 后端：NAS 上 mihomo 以 systemd 服务常驻（controller 127.0.0.1:9099，mixed-port 7899），面板层 panelv6 暴露 /proxy/* 接口，吉隆坡中继经 ssh -R 18090 + nginx /proxy/ 转发。

## v1.9（2026-12-31）
- 新增双通道：IPv6 直连 / Tailscale 直连 / 吉隆坡中继，App 内可手动切换，也可自动回落。
- 构建前由 workflow 从 http://47.250.143.142/uploads/ios-src-v19.zip 拉取源码覆盖工作区（源仓库文件暂未同步，以源码包为准）。
