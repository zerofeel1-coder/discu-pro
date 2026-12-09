# 调解助手 / DiscuPro Mediation Assistant

[简体中文](#简体中文) | [English](#english)

## 简体中文

适配手机浏览器的单用户调解辅助原型。使用 Windows PowerShell 5.1、自带 HTTP 监听器和 JSON 文件存储，无需 Node.js、Python 或额外依赖。

### 当前功能（v1.1.0）

- 引导录入纠纷类型、双方代称、已知经过、诉求、证据和待核实事项。
- 保存、载入、删除服务器上的案件记录。
- 案件档案提供“新建案件”入口；从历史案件切换或新建导致表单内容被清空前，会提示确认。
- 使用每位用户在浏览器中配置的 OpenAI 兼容模型 API 自动生成调解建议和会后复盘。
- 将模型生成的调解工作安排转换为可编辑、可勾选并随案件保存的跟进表单；AI 建议和复盘内容可折叠阅读。
- 调解分析提示模型返回 `analysis` 与 `planItems` JSON；若模型未遵守格式，会保留正文并尝试从编号清单提取工作项，未能提取时可手动新增。
- 会后粘贴已校对的对话转写，补充结果与后续事项，并保存复盘记录。
- 手机窄屏布局。
- 支持简体中文和英文界面；AI 分析、工作安排及复盘按当前界面语言生成。英文模式下，含中日韩文字或缺少规定英文标题的模型响应会被拒绝，不会保存或显示。历史 AI 内容按生成语言隔离；用户录入的案件资料不会自动翻译。

用户可在网页设置自己的 API HTTPS 地址、模型名称和 API Token。Token 显式保存到当前浏览器的 `localStorage`；仅在执行分析或复盘时随 HTTPS 请求短暂发送到本站后端，再由后端转发给用户选择的服务商。Token 不写入案件 JSON、应用日志或服务器配置文件。任何可运行于该浏览器配置文件中的脚本都可能读取本地 Token，因此只在可信设备保存，并使用可信服务商。

现有调解工作流不自动录音或转写；另提供独立的[语音识别工具](./speech.html)，支持本地音频分段识别、用户主动启动的麦克风分段识别，以及中文原文/英文翻译切换。互联网案例检索仍未实现。后端没有联网搜索能力，模型提示词会要求明确说明尚未检索，不得编造案例、来源和结果。

### 语音识别工具

登录后点击页面顶部“语音识别工具”，或直接访问部署路径下的 `speech.html`。工具复用本站访问密码；在语音识别页面手动填写星辰 MaaS API Key，可选择仅保存在当前浏览器。Key 仅随当前识别/翻译请求发送到本站后端，再转发到固定的星辰 MaaS API，不写入服务器文件或日志。

- 本地音频经浏览器解码并转换为 16 kHz、单声道 PCM，按最多 45 秒一段调用短语音识别接口；较长文件因此可分段处理。单个音频段遵守接口 4 MB Base64 限制，浏览器文件大小上限为 100 MB。
- 公网部署在 Nginx 反向代理后时，调解路由的请求体上限需至少设置为 8 MB（`client_max_body_size 8m;`），否则较大的音频片段可能被代理以 HTTP 413 拒绝。
- 实时录入仅在用户点击开始并授权麦克风后进行，浏览器每约 8 秒提交一个音频片段；点击停止会提交最后一段。此功能是分段准实时识别，不是 WebSocket 流式识别。
- “中文原文”显示识别文本；“English 翻译”使用同一 API Key 调用 MaaS 的 `Xing4.1-Preview` Chat Completions 接口翻译。该 Key 必须具有相应模型权限；翻译接口不可用时会明确显示错误，不会伪装成英文识别结果。
- 使用实时麦克风需要 HTTPS（或 localhost）及浏览器麦克风权限。上传/录音前须取得相关人员授权；停止后页面不会保留原始音频，但识别文本只保留在当前页面内存，刷新或关闭页面即清除。

该工具当前使用文档中的短语音识别接口和逐段上传的浏览器实现，不使用文档中的异步大文件 `file_link` 任务接口或 Xing-Audio4.0 WebSocket 二进制流协议。若部署需要这些接口的服务端上传/回调或低延迟流式能力，应另行实现和验收。

### 在 Windows 上运行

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

### 开机常驻运行（不依赖 VS Code）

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

### 使用个人模型 API

1. 登录工具，在页面“个人模型设置”中填写服务商提供的完整 OpenAI 兼容 Chat Completions HTTPS 地址、模型 ID 和自己的 API Token。
2. 选择“保存到此浏览器”。设置只保存在当前浏览器的 `localStorage`；换设备或清除浏览器站点数据后需重新填写。
3. 点击调解分析或会后复盘前，确认授权提示。当前请求会把 Token 和相应案件文本经 HTTPS 发送到本站，再转发到该 Token 对应的模型服务商。
4. 点击“清除本机 Token”可删除当前浏览器中保存的模型设置。API 用量、账单及 Token 权限由服务商账户控制。

服务端不会将个人 Token 保存到磁盘、案件 JSON 或应用日志。后端只接受 HTTPS 公网主机名，拒绝解析到本机、私有网段或保留地址的模型 API，并禁用 HTTP 重定向。请只使用可信的服务商地址，切勿在共享或不可信设备保存 Token；浏览器本地存储不是加密保险箱。分析和复盘请求的最大输出预算为 8000 tokens，实际用量依服务商计费规则。

升级说明：旧版可能在 `%ProgramData%\DiscuProMediation\api-key.dpapi` 留有机器级 DPAPI 加密的服务端模型密钥。新版不再读取该文件，也不会自动删除它；确认不再需要后，可由管理员单独清理该旧文件。

### 重要安全边界

- HTTP 不加密访问流量。访问密码、案件内容和 AI 响应可能被网络中间方读取或篡改；单用户和密码登录不能解决这个问题。
- JSON 案件文件以明文保存在服务器磁盘上。当前原型没有加密存储、备份、自动清理、审计或完善的账户体系。
- 模型 API 分析会把用户选择的案件文本和 API Token 发送到所选服务商；请先去标识化，并确认相应授权与服务条款。本站仅在处理当前请求期间使用 Token，不做持久保存。
- **本版本只用于虚构测试资料。**真实当事人资料、证件信息、联系方式和录音内容，在配置 HTTPS、网络访问控制、数据保护与备份策略前不得录入。
- AI 输出只是工作参考，不是法律意见或调解决定；务必核对事实，尊重自愿原则，并由调解员作最终判断。

后续可以增加音频转写、用户可控的案例检索，以及数据导出/删除策略。

## English

A single-user mediation-support prototype designed for mobile browsers. It runs on Windows PowerShell 5.1 with the built-in HTTP listener and JSON file storage; Node.js, Python, and additional dependencies are not required.

### Features (v1.1.0)

- Guided intake for the dispute type, party aliases, known facts, requests, evidence, and items to verify.
- Save, load, and delete case records stored on the server.
- A “New Case” entry in the case archive. The app asks for confirmation before switching cases or starting a new case would clear the current form.
- AI-generated mediation guidance and post-mediation reviews through an OpenAI-compatible model API configured by each user in their browser.
- Converts AI-generated work arrangements into an editable, checkable follow-up form saved with the case. AI guidance and review text can be collapsed for reading.
- Requests `analysis` and `planItems` JSON for mediation analysis. If the model does not follow the format, the app keeps the response text and tries to extract tasks from numbered lists; tasks can also be added manually.
- Post-mediation review from a proofread transcript pasted by the user, with outcome and follow-up details saved to the case.
- Layout optimized for narrow mobile screens.
- Simplified Chinese and English interfaces. AI analyses, work plans, and reviews follow the selected interface language. In English mode, model responses containing CJK text or missing required English headings are rejected rather than saved or displayed. Saved AI content in another language is isolated; user-entered case information is not translated automatically.

Users can configure their own HTTPS API endpoint, model name, and API token in the web app. The token is explicitly saved in the current browser's `localStorage`. It is sent over HTTPS to this app's backend only when an analysis or review is requested, then forwarded to the provider selected by the user. The token is not written to case JSON, application logs, or server configuration files. Scripts that can run in the same browser profile may be able to read locally stored tokens, so save them only on trusted devices and use a trusted provider.

The mediation workflow does not record or transcribe automatically. A separate [speech recognition tool](./speech.html) supports local audio transcription, user-initiated microphone transcription in short segments, and switching between the Chinese transcript and an English translation. Internet-based case research is still unavailable. The backend has no web-search capability. Prompts ask the model to state clearly when it has not searched and not to invent cases, sources, or outcomes.

### Speech recognition tool

After signing in, choose “Speech recognition” at the top of the app, or open `speech.html` under the deployed path. The tool reuses the app password. Enter a Xingchen MaaS API key on the speech page; it can optionally be saved only in the current browser. The key is sent to this server only with the current recognition/translation request and is forwarded to the fixed MaaS endpoints; it is not written to server files or logs.

- Local audio is decoded and converted in the browser to 16 kHz mono PCM, then submitted to the short-recognition endpoint in chunks of up to 45 seconds. Each chunk observes the API's 4 MB Base64 limit; browser uploads are limited to 100 MB.
- When deployed behind Nginx, set the mediation route's request-body limit to at least 8 MB (`client_max_body_size 8m;`) or larger audio chunks may be rejected by the proxy with HTTP 413.
- Live microphone input starts only after the user clicks Start and grants permission. The browser submits a segment about every 8 seconds; Stop submits the final segment. This is segmented near-real-time recognition, not WebSocket streaming.
- “Chinese transcript” shows the recognition result. “English translation” uses the same API key with the MaaS `Xing4.1-Preview` Chat Completions endpoint. The key must have access to that model; translation failures are shown explicitly rather than presented as English recognition.
- Microphone use requires HTTPS (or localhost) and browser permission. Obtain consent before upload/recording. Raw audio is not retained by the page after processing; transcripts remain in page memory only and are cleared when the page is refreshed or closed.

This tool currently uses the documented short-recognition endpoint with browser-side chunking. It does not use the asynchronous large-file `file_link` task API or the Xing-Audio4.0 WebSocket binary streaming protocol. Server-side upload/callback support or low-latency streaming should be implemented and acceptance-tested separately if required.

### Run on Windows

Open PowerShell in the project directory:

```powershell
.\server.ps1
```

On first run, the app prompts for an access password of at least 12 characters without echoing it. By default, it listens on `http://+:8765/` and can be published behind an Nginx HTTPS reverse proxy. Use your own domain and path, and preserve the existing root site and other paths.

To allow only a local Nginx instance to connect to the app, set the listener prefix to a loopback address. If Windows HTTP.sys reports a URL ACL permission error, configure the corresponding URL ACL for the account running the app:

```powershell
$env:MEDIATION_PREFIX = 'http://127.0.0.1:8765/'
.\server.ps1
```

Configure the Nginx HTTPS site to proxy `/mediation/` to `http://127.0.0.1:8765/` and normalize `/mediation` to the path with a trailing slash. Do not expose port 8765 to the public internet through Windows Firewall or a cloud security group; phones should access the app through an HTTPS domain.

Set `MEDIATION_PREFIX` to change the port or listener prefix. If the app is exposed directly over HTTP, others on the network may read or alter the access password, case data, and model requests.

```powershell
$env:MEDIATION_PREFIX = 'http://+:8765/'
.\server.ps1
```

Access the app from a phone using the HTTPS domain configured for your deployment. Case files are created on the server at `data\cases.json`.

### Run at startup (without VS Code)

The recommended approach is to use Windows Task Scheduler to start the app at boot. Open Windows PowerShell as an administrator and run:

```powershell
Set-Location 'C:\path\to\discu_pro'
powershell.exe -NoProfile -ExecutionPolicy Bypass -File '.\install-service.ps1'
```

The installer asks for the current web-app password (at least 12 characters) through a local secure prompt; the password does not appear in the command line or chat. It is stored under `%ProgramData%\DiscuProMediation\`, which is accessible only to `SYSTEM` and local administrators, and encrypted with machine-scoped DPAPI. The scheduled task runs as `SYSTEM`, listens on `127.0.0.1:8765`, and is proxied by Nginx over HTTPS; it does not require opening port 8765 to the public internet.

Check the task status or view logs:

```powershell
Get-ScheduledTask -TaskName 'DiscuProMediation'
Get-ScheduledTaskInfo -TaskName 'DiscuProMediation'
Get-Content (Join-Path $env:ProgramData 'DiscuProMediation\service.log') -Tail 30
```

After installation, the app starts automatically when the server reboots. Stop it with `Stop-ScheduledTask -TaskName 'DiscuProMediation'`. After updating the app files, stop the task and then run `Start-ScheduledTask -TaskName 'DiscuProMediation'` to reload it.

### Use your own model API

1. Sign in to the app. Under “Personal Model Settings,” enter the provider's full OpenAI-compatible Chat Completions HTTPS endpoint, model ID, and your API token.
2. Choose “Save in this browser.” Settings are stored only in the current browser's `localStorage`; re-enter them on another device or after clearing the browser's site data.
3. Before running a mediation analysis or post-mediation review, confirm the authorization prompt. The request sends the token and relevant case text to this app over HTTPS, then forwards them to the model provider associated with the token.
4. Choose “Clear local token” to remove the model settings saved in the current browser. API usage, billing, and token permissions are managed by the provider's account.

The server does not save personal API tokens to disk, case JSON, or application logs. The backend accepts only HTTPS public hostnames, rejects model API addresses that resolve to the local machine, private networks, or reserved addresses, and disables HTTP redirects. Use only trusted provider endpoints. Do not save tokens on shared or untrusted devices; browser local storage is not an encrypted vault. The maximum output budget for analysis and review requests is 8,000 tokens; actual usage is billed according to the provider's pricing.

Upgrade note: Older versions may have left a machine-encrypted server model key at `%ProgramData%\DiscuProMediation\api-key.dpapi`. Newer versions no longer read this file and do not delete it automatically. An administrator can remove it separately once it is no longer needed.

### Important security boundaries

- HTTP does not encrypt traffic. A network intermediary may read or alter the access password, case content, and AI responses; single-user access and password login do not solve this problem.
- Case JSON files are stored in plaintext on the server. This prototype does not provide encrypted storage, backups, automatic data cleanup, auditing, or a full account system.
- Model API analysis sends the selected case text and API token to the chosen provider. De-identify data first and confirm the applicable authorization and service terms. This app uses the token only while processing the current request and does not persist it.
- **This version is for fictional test data only.** Do not enter real party details, identity-document information, contact details, or recording contents until HTTPS, network access controls, data protection, and backup policies are in place.
- AI output is for reference only, not legal advice or a mediation decision. Verify facts, respect voluntary participation, and leave the final judgment to the mediator.

Future work could include audio transcription, user-controlled case research, and data export/deletion policies.
