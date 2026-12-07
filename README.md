# 调解助手（本机试运行版）

适配手机浏览器的单用户调解辅助原型。使用 Windows PowerShell 5.1、自带 HTTP 监听器和 JSON 文件存储，无需 Node.js、Python 或额外依赖。

## 当前功能

- 引导录入纠纷类型、双方代称、已知经过、诉求、证据和待核实事项。
- 保存、载入、删除服务器上的案件记录。
- 案件档案提供“新建案件”入口；从历史案件切换或新建导致表单内容被清空前，会提示确认。
- 使用每位用户在浏览器中配置的 OpenAI 兼容模型 API 自动生成调解建议和会后复盘。
- 将模型生成的调解工作安排转换为可编辑、可勾选并随案件保存的跟进表单；AI 建议和复盘内容可折叠阅读。
- 调解分析提示模型返回 `analysis` 与 `planItems` JSON；若模型未遵守格式，会保留正文并尝试从编号清单提取工作项，未能提取时可手动新增。
- 会后粘贴已校对的对话转写，补充结果与后续事项，并保存复盘记录。
- 手机窄屏布局。

用户可在网页设置自己的 API HTTPS 地址、模型名称和 API Token。Token 显式保存到当前浏览器的 `localStorage`；仅在执行分析或复盘时随 HTTPS 请求短暂发送到本站后端，再由后端转发给用户选择的服务商。Token 不写入案件 JSON、应用日志或服务器配置文件。任何可运行于该浏览器配置文件中的脚本都可能读取本地 Token，因此只在可信设备保存，并使用可信服务商。

当前版本**不支持**网页实时录音、音频上传/自动转写或互联网案例检索。后端没有联网搜索能力，模型提示词会要求明确说明尚未检索，不得编造案例、来源和结果。

## 在 Windows 上运行

在项目目录打开 PowerShell：

```powershell
.\server.ps1
```

首次运行会以不回显方式提示设置至少 12 位访问密码。默认监听 `http://+:8765/`，可由 Nginx 通过 HTTPS 反向代理发布。使用自有域名和路径，并保持现有根站点及其他子路径不变。

若希望只允许 Nginx 在本机连接应用，可设置监听前缀为回环地址；Windows HTTP.sys 若提示 URL ACL 权限错误，需先为运行账户配置对应 URL ACL：

```powershell
$env:MEDIATION_PREFIX = 'http://127.0.0.1:8765/'
.\server.ps1
```

Nginx 的 HTTPS 站点需将 `/mediation/` 代理到 `http://127.0.0.1:8765/`，并将 `/mediation` 规范化到带尾斜杠路径。不要在 Windows 防火墙或云安全组中开放 8765 到公网；手机应使用 HTTPS 域名访问。

如需换端口或监听前缀，可设置 `MEDIATION_PREFIX`。如果直接以 HTTP 暴露服务，网络中的他人可能读取或篡改访问密码、案件资料和模型请求。

```powershell
$env:MEDIATION_PREFIX = 'http://+:8765/'
.\server.ps1
```

手机通过你配置的 HTTPS 域名访问应用。服务器侧案件文件会创建在 `data\cases.json`。

## 开机常驻运行（不依赖 VS Code）

推荐使用 Windows 任务计划程序在开机时启动应用。以管理员身份打开 Windows PowerShell，运行：

```powershell
Set-Location 'C:\path\to\discu_pro'
powershell.exe -NoProfile -ExecutionPolicy Bypass -File '.\install-service.ps1'
```

安装脚本会要求在本机安全提示中输入当前网页访问密码（至少 12 个字符）；密码不会出现在命令行或聊天中。网页密码保存在只有 `SYSTEM` 与本机管理员可访问的 `%ProgramData%\DiscuProMediation\`，并使用机器级 DPAPI 加密。常驻任务以 `SYSTEM` 身份运行，监听 `127.0.0.1:8765`，由 Nginx 通过 HTTPS 转发；不会要求开放公网 8765 端口。

检查状态或查看日志：

```powershell
Get-ScheduledTask -TaskName 'DiscuProMediation'
Get-ScheduledTaskInfo -TaskName 'DiscuProMediation'
Get-Content (Join-Path $env:ProgramData 'DiscuProMediation\service.log') -Tail 30
```

常驻任务已安装后，重启服务器会自动启动应用；停止应用可执行 `Stop-ScheduledTask -TaskName 'DiscuProMediation'`。更新应用文件后，先停止任务，再运行 `Start-ScheduledTask -TaskName 'DiscuProMediation'` 重新加载。

## 使用个人模型 API

1. 登录工具，在页面“个人模型设置”中填写服务商提供的完整 OpenAI 兼容 Chat Completions HTTPS 地址、模型 ID 和自己的 API Token。
2. 选择“保存到此浏览器”。设置只保存在当前浏览器的 `localStorage`；换设备或清除浏览器站点数据后需重新填写。
3. 点击调解分析或会后复盘前，确认授权提示。当前请求会把 Token 和相应案件文本经 HTTPS 发送到本站，再转发给该 Token 对应的模型服务商。
4. 点击“清除本机 Token”可删除当前浏览器中保存的模型设置。API 用量、账单及 Token 权限由服务商账户控制。

服务端不会将个人 Token 保存到磁盘、案件 JSON 或应用日志。后端只接受 HTTPS 公网主机名，拒绝解析到本机、私有网段或保留地址的模型 API，并禁用 HTTP 重定向。请只使用可信的服务商地址，切勿在共享或不可信设备保存 Token；浏览器本地存储不是加密保险箱。分析和复盘请求的最大输出预算为 8000 tokens，实际用量依服务商计费规则。

升级说明：旧版可能在 `%ProgramData%\DiscuProMediation\api-key.dpapi` 留有机器级 DPAPI 加密的服务端模型密钥。新版不再读取该文件，也不会自动删除它；确认不再需要后，可由管理员单独清理该旧文件。

## 重要安全边界

- HTTP 不加密访问流量。访问密码、案件内容和 AI 响应可能被网络中间方读取或篡改；单用户和密码登录不能解决这个问题。
- JSON 案件文件以明文保存在服务器磁盘上。当前原型没有加密存储、备份、自动清理、审计或完善的账户体系。
- 模型 API 分析会把用户选择的案件文本和 API Token 发送给所选服务商；请先去标识化，并确认相应授权与服务条款。本站仅在处理当前请求期间使用 Token，不做持久保存。
- **本版本只用于虚构测试资料。**真实当事人资料、证件信息、联系方式和录音内容，在配置 HTTPS、网络访问控制、数据保护与备份策略前不得录入。
- AI 输出只是工作参考，不是法律意见或调解决定；务必核对事实，尊重自愿原则，并由调解员作最终判断。

后续可以增加音频转写、用户可控的案例检索，以及数据导出/删除策略。
