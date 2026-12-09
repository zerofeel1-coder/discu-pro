param()

$ErrorActionPreference = 'Stop'
$script:RootPath = $PSScriptRoot
$script:DataDirectory = Join-Path $script:RootPath 'data'
$script:DataPath = Join-Path $script:DataDirectory 'cases.json'
$script:ServiceSecretsDirectory = Join-Path $env:ProgramData 'DiscuProMediation'
$script:MaxBodyLength = 8388608
$script:AppPassword = $env:MEDIATION_APP_PASSWORD

function Get-RequestLanguage {
    param([System.Net.HttpListenerRequest] $Request)

    if ($Request.Headers['X-UI-Language'] -eq 'en') {
        return 'en'
    }
    return 'zh-CN'
}

function Get-LocalizedText {
    param(
        [string] $Language,
        [string] $Chinese,
        [string] $English
    )

    if ($Language -eq 'en') {
        return $English
    }
    return $Chinese
}

function Get-LocalizedApiError {
    param(
        [string] $Message,
        [string] $Language
    )

    if ($Language -ne 'en') {
        return $Message
    }

    $translations = @{
        '请求内容过大，请缩短输入后重试。' = 'The request is too large. Shorten the input and try again.'
        '请求内容不能为空。' = 'The request body cannot be empty.'
        '工作安排最多只能包含 20 项。' = 'A work plan can contain at most 20 tasks.'
        '每项工作安排都必须填写事项。' = 'Each work-plan task must have a title.'
        '请先在“模型设置”中填写 API 地址、模型名称和 API Token。' = 'Enter the API endpoint, model name, and API token in Model Settings first.'
        'API Token 不能为空，且长度不能超过 4096 个字符。' = 'The API token is required and must be no longer than 4,096 characters.'
        'API Token 含有不允许的控制字符。' = 'The API token contains unsupported control characters.'
        '模型名称不能为空，且长度不能超过 200 个字符。' = 'The model name is required and must be no longer than 200 characters.'
        'API 地址不能为空，且长度不能超过 2048 个字符。' = 'The API endpoint is required and must be no longer than 2,048 characters.'
        '模型 API 地址无效。' = 'The model API endpoint is invalid.'
        'API 地址必须是 HTTPS 公网域名，不可包含用户名、密码、查询参数或片段。' = 'The API endpoint must use HTTPS with a public hostname and cannot include credentials, a query, or a fragment.'
        '无法解析模型 API 域名；请检查地址和网络连接。' = 'Could not resolve the model API hostname. Check the endpoint and network connection.'
        '模型 API 域名没有可用的公网地址。' = 'The model API hostname has no usable public address.'
        '模型 API 地址解析到了非公网网络；为保护服务器，不允许连接该地址。' = 'The model API endpoint resolves to a non-public network address. The server will not connect to it.'
        '模型 API 返回的 UTF-8 JSON 无法解析。' = 'The model API returned invalid UTF-8 JSON.'
        '访问密码错误或登录已失效。' = 'The access password is incorrect or the session has expired.'
        '案件编号无效。' = 'The case ID is invalid.'
        '要更新的案件不存在，请重新载入案件列表。' = 'The case to update was not found. Reload the case list and try again.'
        '案件不存在。' = 'The case was not found.'
        '案件编号无效，请先保存案件。' = 'The case ID is invalid. Save the case first.'
        '案件不存在，请先保存案件。' = 'The case was not found. Save the case first.'
        '请至少填写对话记录或调解结果。' = 'Enter a transcript or mediation outcome.'
        '未找到此 API 路径。' = 'The API endpoint was not found.'
        '未找到此页面。' = 'The page was not found.'
        '找不到 index.html。' = 'index.html could not be found.'
        '请填写有效的星辰 MaaS API Key。' = 'Enter a valid Xingchen MaaS API key.'
        '音频数据无效或超过 4 MB 限制。' = 'The audio data is invalid or exceeds the 4 MB limit.'
        '音频数据不是有效的 Base64。' = 'The audio data is not valid Base64.'
        '音频数据不能为空。' = 'The audio data cannot be empty.'
        '音频文件超过短语音识别接口的大小限制。' = 'The audio file exceeds the short-recognition endpoint size limit.'
        '语音识别 API 返回了无法解析的 JSON。' = 'The speech-recognition API returned invalid JSON.'
        '语音识别 API 响应中没有可显示的识别文本。' = 'The speech-recognition API response contained no displayable transcript.'
        '待翻译文本不能为空且不能超过 20,000 个字符。' = 'Text to translate is required and must be no longer than 20,000 characters.'
        'The model returned CJK text while English output was requested. The response was not saved or displayed; retry or use a model that follows the requested language.' = 'The model returned CJK text while English output was requested. The response was not saved or displayed; retry or use a model that follows the requested language.'
        'The model response did not follow the required English headings, so it was not saved or displayed. Retry or use a model that follows the requested format.' = 'The model response did not follow the required English headings, so it was not saved or displayed. Retry or use a model that follows the requested format.'
    }
    if ($translations.ContainsKey($Message)) {
        return $translations[$Message]
    }

    if ($Message -match '^(.+) 超出允许长度。$') {
        $propertyNames = @{
            partyA = 'Party A alias'
            partyB = 'Party B alias'
            disputeType = 'Dispute type'
            summary = 'Case background'
            partyAGoal = 'Party A requests'
            partyBGoal = 'Party B requests'
            evidence = 'Evidence'
            statusNotes = 'Additional notes'
            title = 'Task title'
            owner = 'Task owner'
            due = 'Task timing'
            details = 'Task details'
            transcript = 'Transcript'
            result = 'Mediation outcome'
            followUp = 'Follow-up notes'
        }
        $propertyName = [string]$Matches[1]
        if ($propertyNames.ContainsKey($propertyName)) {
            return "$($propertyNames[$propertyName]) exceeds the allowed length."
        }
        return 'A text field exceeds the allowed length.'
    }
    if ($Message -match '模型在输出上限内未生成最终文本（finish_reason=([^,]*), content_type=([^,]*), message_fields=([^）]*)）') {
        return "The model did not return final text before the output limit (finish_reason=$($Matches[1]), content_type=$($Matches[2]), message_fields=$($Matches[3])). Hidden reasoning is not displayed. Shorten the case details or increase the output limit, then try again."
    }
    if ($Message -match '模型 API 响应中没有可显示文本（choices=([^,]*), finish_reason=([^,]*), content_type=([^,]*), message_fields=([^）]*)）') {
        return "The model API response contained no displayable text (choices=$($Matches[1]), finish_reason=$($Matches[2]), content_type=$($Matches[3]), message_fields=$($Matches[4])). Response bodies and secrets were not logged or displayed."
    }
    if ($Message -match '模型 API 请求失败（HTTP (\d+)）') {
        return "The model API request failed (HTTP $($Matches[1])). Check the API key, model name, quota, and endpoint compatibility."
    }
    if ($Message -match '语音识别 API 请求失败（HTTP (\d+)）') {
        return "The speech-recognition API request failed (HTTP $($Matches[1])). Check the API key and MaaS account access."
    }
    if ($Message.StartsWith('无法连接语音识别 API：')) {
        return 'Could not connect to the speech-recognition API. Check the network connection.'
    }
    if ($Message.StartsWith('无法连接模型 API：')) {
        return 'Could not connect to the model API. Check the endpoint and network connection.'
    }

    return 'The request failed unexpectedly. Review the input and server logs, then try again.'
}

function Unprotect-MachineSecret {
    param([string] $Path)

    try {
        Add-Type -AssemblyName System.Security
        $protectedBytes = [System.IO.File]::ReadAllBytes($Path)
        $entropy = [System.Text.Encoding]::UTF8.GetBytes('DiscuPro|LocalMachine|v1')
        $plainBytes = [System.Security.Cryptography.ProtectedData]::Unprotect(
            $protectedBytes,
            $entropy,
            [System.Security.Cryptography.DataProtectionScope]::LocalMachine
        )
        return [System.Text.Encoding]::UTF8.GetString($plainBytes)
    }
    catch {
        throw '受保护的本机配置无法读取或解密。请重新运行 install-service.ps1。'
    }
    finally {
        if ($protectedBytes) {
            [Array]::Clear($protectedBytes, 0, $protectedBytes.Length)
        }
        if ($plainBytes) {
            [Array]::Clear($plainBytes, 0, $plainBytes.Length)
        }
    }
}

if ([string]::IsNullOrWhiteSpace($script:AppPassword)) {
    $appPasswordPath = Join-Path $script:ServiceSecretsDirectory 'app-password.dpapi'
    if (Test-Path -LiteralPath $appPasswordPath -PathType Leaf) {
        $script:AppPassword = Unprotect-MachineSecret -Path $appPasswordPath
    }
}

if ([string]::IsNullOrWhiteSpace($script:AppPassword)) {
    if ($env:MEDIATION_SERVICE_MODE -eq '1') {
        throw '常驻服务缺少受保护的访问密码，请重新运行 install-service.ps1。'
    }
    $securePassword = Read-Host -Prompt 'Create an app password (12+ characters)' -AsSecureString
    $passwordPointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($securePassword)
    try {
        $script:AppPassword = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($passwordPointer)
    }
    finally {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($passwordPointer)
    }
}

if ($script:AppPassword.Length -lt 12) {
    throw 'MEDIATION_APP_PASSWORD must be at least 12 characters.'
}

function Send-Response {
    param(
        [System.Net.HttpListenerContext] $Context,
        [int] $StatusCode,
        [byte[]] $Bytes,
        [string] $ContentType
    )

    $Context.Response.StatusCode = $StatusCode
    $Context.Response.ContentType = $ContentType
    $Context.Response.ContentEncoding = [System.Text.Encoding]::UTF8
    $Context.Response.Headers['Cache-Control'] = 'no-store'
    $Context.Response.Headers['X-Content-Type-Options'] = 'nosniff'
    $Context.Response.ContentLength64 = $Bytes.Length
    $Context.Response.OutputStream.Write($Bytes, 0, $Bytes.Length)
    $Context.Response.Close()
}

function Send-Json {
    param(
        [System.Net.HttpListenerContext] $Context,
        [int] $StatusCode,
        [object] $Value
    )

    $json = ConvertTo-Json -InputObject $Value -Depth 30 -Compress
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($json)
    Send-Response -Context $Context -StatusCode $StatusCode -Bytes $bytes -ContentType 'application/json; charset=utf-8'
}

function Read-RequestJson {
    param([System.Net.HttpListenerRequest] $Request)

    if ($Request.ContentLength64 -gt $script:MaxBodyLength) {
        throw '请求内容过大，请缩短输入后重试。'
    }
    $reader = New-Object -TypeName System.IO.StreamReader -ArgumentList @($Request.InputStream, [System.Text.Encoding]::UTF8)
    $builder = New-Object System.Text.StringBuilder
    $buffer = New-Object char[] 8192
    try {
        while (($read = $reader.Read($buffer, 0, $buffer.Length)) -gt 0) {
            if ($builder.Length + $read -gt $script:MaxBodyLength) {
                throw '请求内容过大，请缩短输入后重试。'
            }
            [void]$builder.Append($buffer, 0, $read)
        }
    }
    finally {
        $reader.Dispose()
    }
    $body = $builder.ToString()
    if ([string]::IsNullOrWhiteSpace($body)) {
        throw '请求内容不能为空。'
    }
    return ($body | ConvertFrom-Json -ErrorAction Stop)
}

function Read-Cases {
    if (-not (Test-Path -LiteralPath $script:DataPath)) {
        return @()
    }
    $json = [System.IO.File]::ReadAllText($script:DataPath, [System.Text.Encoding]::UTF8)
    if ([string]::IsNullOrWhiteSpace($json)) {
        return @()
    }
    $records = ConvertFrom-Json -InputObject $json -ErrorAction Stop
    foreach ($record in $records) {
        Write-Output $record
    }
}

function Write-Cases {
    param([object[]] $Cases)

    if (-not (Test-Path -LiteralPath $script:DataDirectory)) {
        New-Item -ItemType Directory -Path $script:DataDirectory -Force | Out-Null
    }
    $json = ConvertTo-Json -InputObject @($Cases) -Depth 30
    $temporaryPath = $script:DataPath + '.tmp'
    $encoding = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false
    [System.IO.File]::WriteAllText($temporaryPath, $json, $encoding)
    Move-Item -LiteralPath $temporaryPath -Destination $script:DataPath -Force
}

function Get-CaseById {
    param(
        [object[]] $Cases,
        [string] $Id
    )

    return ($Cases | Where-Object { $_.id -eq $Id } | Select-Object -First 1)
}

function Get-ValidatedText {
    param(
        [object] $Value,
        [string] $Property,
        [int] $MaximumLength
    )

    $text = [string]$Value.$Property
    if ($text.Length -gt $MaximumLength) {
        throw "$Property 超出允许长度。"
    }
    return $text.Trim()
}

function Get-ValidatedPlanItems {
    param([object] $Items)

    $validatedItems = @()
    foreach ($item in @($Items)) {
        if ($null -eq $item) {
            continue
        }
        if ($validatedItems.Count -ge 20) {
            throw '工作安排最多只能包含 20 项。'
        }

        $title = Get-ValidatedText $item 'title' 300
        if ([string]::IsNullOrWhiteSpace($title)) {
            throw '每项工作安排都必须填写事项。'
        }
        $done = $false
        if ($item.done -is [bool]) {
            $done = $item.done
        }
        $validatedItems += [PSCustomObject]@{
            id = [Guid]::NewGuid().ToString()
            title = $title
            owner = (Get-ValidatedText $item 'owner' 120)
            due = (Get-ValidatedText $item 'due' 120)
            details = (Get-ValidatedText $item 'details' 1000)
            done = $done
        }
    }
    return $validatedItems
}

function Get-CaseRecord {
    param([object] $Payload)

    $planItems = @()
    if ($Payload.PSObject.Properties['planItems']) {
        $planItems = @(Get-ValidatedPlanItems $Payload.planItems)
    }
    $analysisLanguage = 'zh-CN'
    if ($Payload.PSObject.Properties['analysisLanguage'] -and $Payload.analysisLanguage -eq 'en') {
        $analysisLanguage = 'en'
    }
    return [PSCustomObject]@{
        id = [string]$Payload.id
        partyA = (Get-ValidatedText $Payload 'partyA' 80)
        partyB = (Get-ValidatedText $Payload 'partyB' 80)
        disputeType = (Get-ValidatedText $Payload 'disputeType' 120)
        summary = (Get-ValidatedText $Payload 'summary' 12000)
        partyAGoal = (Get-ValidatedText $Payload 'partyAGoal' 5000)
        partyBGoal = (Get-ValidatedText $Payload 'partyBGoal' 5000)
        evidence = (Get-ValidatedText $Payload 'evidence' 8000)
        statusNotes = (Get-ValidatedText $Payload 'statusNotes' 5000)
        planItems = $planItems
        analysisLanguage = $analysisLanguage
    }
}

function Get-PlanItemsFromText {
    param(
        [string] $Text,
        [string] $Language = 'zh-CN'
    )

    $items = @()
    $inPlanSection = $false
    foreach ($line in ($Text -split "`r?`n")) {
        if (-not $inPlanSection) {
            if ($Language -eq 'en' -and $line -match '^\s*7[.)]\s*.*(?:workflow|follow-up|work plan|action plan)') {
                $inPlanSection = $true
            }
            elseif ($Language -ne 'en' -and $line -match '^\s*(?:七|7)[、.．]\s*.*(?:工作安排|下一步清单|工作清单)') {
                $inPlanSection = $true
            }
            continue
        }
        if (($Language -eq 'en' -and $line -match '^\s*8[.)]') -or
            ($Language -ne 'en' -and $line -match '^\s*(?:八|8)[、.．]')) {
            break
        }
        if ($line -match '^\s*(?:[-*•]|\d+[、.．)])\s*(.+?)\s*$') {
            $title = $Matches[1].Trim()
            if (-not [string]::IsNullOrWhiteSpace($title)) {
                $items += [PSCustomObject]@{
                    title = $title
                    owner = Get-LocalizedText -Language $Language -Chinese '待确认' -English 'To be confirmed'
                    due = Get-LocalizedText -Language $Language -Chinese '待确认' -English 'To be confirmed'
                    details = Get-LocalizedText -Language $Language -Chinese '请核对事项并补充完成标准。' -English 'Verify the task and add completion criteria.'
                    done = $false
                }
            }
        }
        if ($items.Count -ge 10) {
            break
        }
    }
    return $items
}

function Convert-AiAnalysisResponse {
    param(
        [string] $Text,
        [string] $Language = 'zh-CN'
    )

    $analysis = $Text.Trim()
    $planItems = @()
    $planWarning = ''

    if ($analysis.StartsWith('{')) {
        $structured = $null
        try {
            $structured = ConvertFrom-Json -InputObject $analysis -ErrorAction Stop
        }
        catch {
            $planWarning = Get-LocalizedText -Language $Language `
                -Chinese '模型返回的 JSON 格式未通过校验；已尝试从普通文本中提取工作安排。' `
                -English 'The model returned invalid JSON. The app tried to extract work-plan tasks from the text.'
        }
        if ($structured -and $structured.PSObject.Properties['analysis']) {
            $structuredAnalysis = [string]$structured.analysis
            if (-not [string]::IsNullOrWhiteSpace($structuredAnalysis)) {
                $analysis = $structuredAnalysis.Trim()
                try {
                    if ($structured.PSObject.Properties['planItems']) {
                        $planItems = @(Get-ValidatedPlanItems $structured.planItems)
                    }
                }
                catch {
                    $planWarning = Get-LocalizedText -Language $Language `
                        -Chinese '模型工作安排中的字段格式不合格；已尝试从分析正文提取工作清单。' `
                        -English 'The model returned invalid work-plan fields. The app tried to extract tasks from the analysis text.'
                }
                if ($planItems.Count -gt 0) {
                    return [PSCustomObject]@{
                        analysis = $analysis
                        planItems = $planItems
                        planWarning = ''
                    }
                }
                if ([string]::IsNullOrWhiteSpace($planWarning)) {
                    $planWarning = Get-LocalizedText -Language $Language `
                        -Chinese '模型没有提供结构化工作安排；分析正文已保留，请手动新增事项。' `
                        -English 'The model did not provide a structured work plan. The analysis was kept; add tasks manually.'
                }
            }
        }
    }

    $pattern = '(?s)<!--MEDIATION_PLAN_JSON-->\s*(.*?)\s*<!--END_MEDIATION_PLAN_JSON-->'
    $match = [System.Text.RegularExpressions.Regex]::Match($analysis, $pattern)
    if ($match.Success) {
        $planJson = $match.Groups[1].Value.Trim()
        $planJson = $planJson -replace '^\s*```(?:json)?\s*', ''
        $planJson = $planJson -replace '\s*```\s*$', ''
        try {
            $parsedItems = ConvertFrom-Json -InputObject $planJson -ErrorAction Stop
            $planItems = @(Get-ValidatedPlanItems $parsedItems)
        }
        catch {
            $planWarning = Get-LocalizedText -Language $Language `
                -Chinese '模型返回的工作安排格式未通过校验；已尝试从普通文本中提取。' `
                -English 'The model returned an invalid work plan. The app tried to extract tasks from the text.'
        }
        $analysis = [System.Text.RegularExpressions.Regex]::Replace($analysis, $pattern, '').Trim()
    }

    if ($planItems.Count -eq 0) {
        $planItems = @(Get-PlanItemsFromText -Text $analysis -Language $Language)
        if ($planItems.Count -gt 0) {
            $planWarning = Get-LocalizedText -Language $Language `
                -Chinese '已从文本工作清单提取事项；请补充或核对负责人、时间和完成标准。' `
                -English 'Tasks were extracted from the text. Add or verify owners, timing, and completion criteria.'
        }
        elseif ([string]::IsNullOrWhiteSpace($planWarning)) {
            $planWarning = Get-LocalizedText -Language $Language `
                -Chinese '模型未返回可识别的工作安排；分析正文已保留，请手动新增事项。' `
                -English 'No recognizable work-plan tasks were returned. The analysis was kept; add tasks manually.'
        }
    }

    $planItems = @(Get-ValidatedPlanItems $planItems)
    return [PSCustomObject]@{
        analysis = $analysis
        planItems = $planItems
        planWarning = $planWarning
    }
}

function Get-CasePrompt {
    param(
        [object] $Case,
        [string] $Language = 'zh-CN'
    )

    $caseInput = [PSCustomObject]@{
        partyA = $Case.partyA
        partyB = $Case.partyB
        disputeType = $Case.disputeType
        summary = $Case.summary
        partyAGoal = $Case.partyAGoal
        partyBGoal = $Case.partyBGoal
        evidence = $Case.evidence
        statusNotes = $Case.statusNotes
        planItems = @($Case.planItems)
    }
    $caseJson = ConvertTo-Json -InputObject $caseInput -Depth 20
    if ($Language -eq 'en') {
        return @"
You are an assistant for civil dispute mediation. Analyze only the information provided. Do not invent facts, legal grounds, precedents, or web-search results. Clearly distinguish party statements, verified facts, items to verify, and analytical hypotheses. Remain neutral and respectful; do not prejudge responsibility or suggest coercive or manipulative language. Remind the mediator to verify key information and assess safety and voluntary participation, and to seek qualified legal advice when appropriate. This is not legal advice and does not replace the mediator's judgment.

Write all model-authored content in English. Paraphrase source material in English rather than quoting Chinese or other non-English text. Refer to the parties as Party A and Party B; do not repeat personal names or identifying details. Do not output internal reasoning.

The final response must be exactly one valid JSON object, with no Markdown fences, preamble, or extra fields. It must contain these two fields:
{
  "analysis": "English mediation analysis organized under the seven headings below",
  "planItems": [
    {
      "title": "One specific, actionable follow-up task",
      "owner": "Suggested owner or To be confirmed",
      "due": "Suggested timing or To be confirmed",
      "details": "What to verify or the completion criteria",
      "done": false
    }
  ]
}

Format requirements:
- The analysis must contain these seven sections, using these exact headings: 1. Known information and facts to verify; 2. Possible core requests of each party (label hypotheses); 3. Communication priorities and suggested questions; 4. Negotiable options (state assumptions, benefits, and drawbacks; do not decide for the parties); 5. Respectful suggested wording for Party A and Party B; 6. Comparable cases; 7. Mediator workflow and follow-up plan.
- Section 6, Comparable cases: internet search is not connected. Do not claim to have searched online and do not invent cases, sources, or outcomes. State that research remains to be done and suggest search keywords without personal identifiers.
- Keep each section concise, with no more than two key points. Include at most six brief tasks in planItems. Every task must contain title, owner, due, details, and a Boolean done value. Tasks must follow from the case information; do not invent promises. If no specific task is justified, provide one task for the mediator to confirm.
- Escape newlines and quotation marks in the analysis string according to JSON rules.

Case information:
$caseJson
"@
    }
    return @"
你是民事纠纷调解工作的辅助工具。请仅依据提供的信息分析，不要补造事实、法律依据、判例或互联网检索结果。明确区分当事人陈述、已核实事实、待核实信息和分析推测；尊重双方，不预断责任，不提供强迫或操纵式话术。提醒调解员核对关键信息、评估安全与自愿性，必要时建议寻求专业法律意见。内容不是法律意见，也不代替调解员判断。

请简洁作答，不要输出内部推理过程。最终回复只能是一个合法 JSON 对象，不能添加 Markdown 代码围栏、前后说明或其他字段。必须包含以下两个字段：
{
  "analysis": "中文调解分析正文，按下述七个标题分段",
  "planItems": [
    {
      "title": "一项具体、可执行的跟进事项",
      "owner": "建议负责人或待确认",
      "due": "建议时间或待确认",
      "details": "核对内容或完成标准",
      "done": false
    }
  ]
}

格式约束：
- analysis 必须包含以下七部分，分段标题请原样使用：一、双方已知情况与待核实事实；二、双方可能的核心诉求（标明推测）；三、沟通关键点与建议提问；四、可协商的方案选项（列明前提、利弊，不替当事人决定）；五、分别面向双方的尊重式沟通话术；六、同类案例；七、调解员过程工作安排建议。
- 六、同类案例：当前没有接入互联网搜索，不得声称已联网检索，不得编造案例、来源或结果；请写明尚待检索，并给出不含个人身份信息的搜索关键词。
- analysis 每部分最多列 2 条重点，保持简明；planItems 最多 6 项，每项简短、具体。每项都要包含 title、owner、due、details、done，done 必须是布尔值。事项应来自案情分析，不得虚构承诺；确无具体安排时，提供一项待调解员确认的事项。
- analysis 字符串中的换行和引号必须按 JSON 规则转义。

案件信息：
$caseJson
"@
}

function Get-ReviewPrompt {
    param(
        [object] $Case,
        [string] $Transcript,
        [string] $Result,
        [string] $FollowUp,
        [string] $Language = 'zh-CN'
    )

    if ($Language -eq 'en') {
        $reviewInput = @{
            DisputeType = $Case.disputeType
            KnownBackground = $Case.summary
            PartyARequests = $Case.partyAGoal
            PartyBRequests = $Case.partyBGoal
            Transcript = $Transcript
            MediationOutcome = $Result
            FollowUp = $FollowUp
        } | ConvertTo-Json -Depth 12
        return @"
You are an assistant for documenting and reviewing a civil mediation. Summarize only the provided information. Do not infer missing facts or invent promises or agreement terms. Distinguish confirmed events from uncertainty. Be neutral, concise, and respectful; explicitly identify anything that requires a person to verify or add. This summary is not a formal legal document.

Write all model-authored content in English. Paraphrase source material in English rather than quoting Chinese or other non-English text. Refer to the parties as Party A and Party B; do not repeat personal names or identifying details. Do not output internal reasoning. Keep each section concise and prioritize facts, unresolved issues, and follow-up actions.

Use these exact headings:
1. Mediation process summary
2. Main positions, concerns, and areas of agreement
3. Confirmed outcomes or agreement terms (only restate the input)
4. Unresolved issues or items requiring verification
5. Follow-up actions (owner, task, and deadline; use "To be confirmed" when not provided)
6. Mediator's reflection and suggestions for the next conversation

Record:
$reviewInput
"@
    }

    $reviewInput = @{
        案件类型 = $Case.disputeType
        已知背景 = $Case.summary
        一方已表达的诉求 = $Case.partyAGoal
        另一方已表达的诉求 = $Case.partyBGoal
        对话转写 = $Transcript
        调解结果 = $Result
        后续事项 = $FollowUp
    } | ConvertTo-Json -Depth 12
    return @"
你是民事纠纷调解工作的记录与复盘助手。请只总结输入内容，不要推断未提供的事实，不要虚构双方承诺或调解协议。将明确发生的事实与不确定内容区分开。中立、简明、尊重双方；如记录不足，明确指出需人工补充核对。不要把本总结当作正式法律文书。
不要输出内部推理过程；每个部分简明扼要，优先保留事实、未解决问题和可跟进事项。

请用中文按以下标题输出：
一、调解过程摘要
二、双方表达的主要立场、关切与共识
三、已确认的结果或协议要点（仅复述输入）
四、尚未解决或需补充核实的问题
五、后续行动清单（负责人、事项、期限；未提供则标注“待确认”）
六、调解员复盘与下次沟通建议

记录：
$reviewInput
"@
}

function Assert-ModelResponseLanguage {
    param(
        [string] $Text,
        [string] $Language,
        [ValidateSet('analysis', 'review')]
        [string] $Kind
    )

    if ($Language -ne 'en') {
        return
    }
    if ($Text -match '[\u3040-\u30ff\u3400-\u9fff\uac00-\ud7af]') {
        throw 'The model returned CJK text while English output was requested. The response was not saved or displayed; retry or use a model that follows the requested language.'
    }

    if ($Kind -eq 'analysis') {
        $requiredHeadings = @(
            '1. Known information and facts to verify',
            '2. Possible core requests of each party (label hypotheses)',
            '3. Communication priorities and suggested questions',
            '4. Negotiable options (state assumptions, benefits, and drawbacks; do not decide for the parties)',
            '5. Respectful suggested wording for Party A and Party B',
            '6. Comparable cases',
            '7. Mediator workflow and follow-up plan'
        )
    }
    else {
        $requiredHeadings = @(
            '1. Mediation process summary',
            '2. Main positions, concerns, and areas of agreement',
            '3. Confirmed outcomes or agreement terms (only restate the input)',
            '4. Unresolved issues or items requiring verification',
            '5. Follow-up actions (owner, task, and deadline; use "To be confirmed" when not provided)',
            "6. Mediator's reflection and suggestions for the next conversation"
        )
    }
    foreach ($heading in $requiredHeadings) {
        if (-not $Text.Contains($heading)) {
            throw 'The model response did not follow the required English headings, so it was not saved or displayed. Retry or use a model that follows the requested format.'
        }
    }
}

function Test-PublicModelApiAddress {
    param([System.Net.IPAddress] $Address)

    if ([System.Net.IPAddress]::IsLoopback($Address) -or $Address.IsIPv6LinkLocal -or
        $Address.IsIPv6SiteLocal -or $Address.IsIPv6Multicast -or $Address.Equals([System.Net.IPAddress]::Any) -or
        $Address.Equals([System.Net.IPAddress]::IPv6Any)) {
        return $false
    }

    if ($Address.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetworkV6) {
        $bytes = $Address.GetAddressBytes()
        if ($Address.IsIPv4MappedToIPv6) {
            return Test-PublicModelApiAddress -Address $Address.MapToIPv4()
        }
        return ($bytes[0] -band 0xE0) -eq 0x20 -and
            -not ($bytes[0] -eq 0x20 -and $bytes[1] -eq 0x01 -and $bytes[2] -eq 0x0D -and $bytes[3] -eq 0xB8)
    }

    if ($Address.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
        return $false
    }

    $bytes = $Address.GetAddressBytes()
    if ($bytes[0] -eq 0 -or $bytes[0] -eq 10 -or $bytes[0] -eq 127 -or $bytes[0] -ge 224 -or
        ($bytes[0] -eq 169 -and $bytes[1] -eq 254) -or
        ($bytes[0] -eq 172 -and $bytes[1] -ge 16 -and $bytes[1] -le 31) -or
        ($bytes[0] -eq 192 -and $bytes[1] -eq 168) -or
        ($bytes[0] -eq 100 -and $bytes[1] -ge 64 -and $bytes[1] -le 127) -or
        ($bytes[0] -eq 192 -and $bytes[1] -eq 0 -and $bytes[2] -eq 0) -or
        ($bytes[0] -eq 192 -and $bytes[1] -eq 0 -and $bytes[2] -eq 2) -or
        ($bytes[0] -eq 198 -and ($bytes[1] -eq 18 -or $bytes[1] -eq 19)) -or
        ($bytes[0] -eq 198 -and $bytes[1] -eq 51 -and $bytes[2] -eq 100) -or
        ($bytes[0] -eq 203 -and $bytes[1] -eq 0 -and $bytes[2] -eq 113)) {
        return $false
    }

    return $true
}

function Get-ModelRequestConfig {
    param([object] $Payload)

    $config = $Payload.modelConfig
    if (-not $config) {
        throw '请先在“模型设置”中填写 API 地址、模型名称和 API Token。'
    }

    $apiKey = ([string]$config.apiKey).Trim()
    $model = ([string]$config.model).Trim()
    $endpoint = ([string]$config.endpoint).Trim()
    if ([string]::IsNullOrWhiteSpace($apiKey) -or $apiKey.Length -gt 4096) {
        throw 'API Token 不能为空，且长度不能超过 4096 个字符。'
    }
    if ($apiKey -match '[\x00-\x1F\x7F]') {
        throw 'API Token 含有不允许的控制字符。'
    }
    if ([string]::IsNullOrWhiteSpace($model) -or $model.Length -gt 200) {
        throw '模型名称不能为空，且长度不能超过 200 个字符。'
    }
    if ([string]::IsNullOrWhiteSpace($endpoint) -or $endpoint.Length -gt 2048) {
        throw 'API 地址不能为空，且长度不能超过 2048 个字符。'
    }

    try {
        $endpointUri = [Uri]$endpoint
    }
    catch {
        throw '模型 API 地址无效。'
    }
    $literalAddress = $null
    if (-not $endpointUri.IsAbsoluteUri -or $endpointUri.Scheme -ne 'https' -or
        -not [string]::IsNullOrWhiteSpace($endpointUri.UserInfo) -or
        -not [string]::IsNullOrWhiteSpace($endpointUri.Query) -or
        -not [string]::IsNullOrWhiteSpace($endpointUri.Fragment) -or
        [System.Net.IPAddress]::TryParse($endpointUri.DnsSafeHost, [ref]$literalAddress)) {
        throw 'API 地址必须是 HTTPS 公网域名，不可包含用户名、密码、查询参数或片段。'
    }

    try {
        $addresses = [System.Net.Dns]::GetHostAddresses($endpointUri.DnsSafeHost)
    }
    catch {
        throw '无法解析模型 API 域名；请检查地址和网络连接。'
    }
    if ($addresses.Count -eq 0) {
        throw '模型 API 域名没有可用的公网地址。'
    }
    foreach ($address in $addresses) {
        if (-not (Test-PublicModelApiAddress -Address $address)) {
            throw '模型 API 地址解析到了非公网网络；为保护服务器，不允许连接该地址。'
        }
    }

    return @{
        ApiKey = $apiKey
        Model = $model.Trim()
        Endpoint = $endpointUri
    }
}

function Get-ModelResponseText {
    param([object] $ResponseData)

    $choices = @($ResponseData.choices)
    $choice = $null
    if ($choices.Count -gt 0) {
        $choice = $choices[0]
    }

    $message = $null
    if ($choice) {
        $message = $choice.message
    }
    $content = $null
    if ($message -and $message.PSObject.Properties['content']) {
        $content = $message.content
    }

    $text = ''
    if ($content -is [string]) {
        $text = $content
    }
    elseif ($content -is [Array]) {
        $textParts = @()
        foreach ($part in $content) {
            if ($part -is [string]) {
                $textParts += $part
                continue
            }
            if ($part -and $part.PSObject.Properties['text']) {
                $type = [string]$part.type
                if ([string]::IsNullOrWhiteSpace($type) -or $type -in @('text', 'output_text')) {
                    $textParts += [string]$part.text
                }
            }
        }
        $text = $textParts -join ''
    }
    elseif ($content -and $content.PSObject.Properties['text']) {
        $text = [string]$content.text
    }

    if ([string]::IsNullOrWhiteSpace($text) -and $choice -and $choice.PSObject.Properties['text']) {
        $text = [string]$choice.text
    }
    if ([string]::IsNullOrWhiteSpace($text) -and $ResponseData.PSObject.Properties['output_text']) {
        $text = [string]$ResponseData.output_text
    }
    if (-not [string]::IsNullOrWhiteSpace($text)) {
        return $text.Trim()
    }

    $contentType = 'null'
    if ($null -ne $content) {
        $contentType = $content.GetType().Name
    }
    $messageFields = ''
    if ($message) {
        $messageFields = @($message.PSObject.Properties.Name) -join ','
    }
    $finishReason = ''
    if ($choice -and $choice.PSObject.Properties['finish_reason']) {
        $finishReason = [string]$choice.finish_reason
    }
    if ($finishReason -eq 'length') {
        throw "模型在输出上限内未生成最终文本（finish_reason=length, content_type=$contentType, message_fields=$messageFields）。内部推理内容不会作为调解建议显示；请缩短案情或提高输出上限后重试。"
    }
    throw "模型 API 响应中没有可显示文本（choices=$($choices.Count), finish_reason=$finishReason, content_type=$contentType, message_fields=$messageFields）。未记录或显示响应正文与密钥。"
}

function Invoke-ModelChatCompletion {
    param(
        [string] $Prompt,
        [int] $MaximumTokens,
        [hashtable] $ModelConfig
    )

    $requestBody = @{
        model = $ModelConfig.Model
        messages = @(
            @{
                role = 'user'
                content = $Prompt
            }
        )
        temperature = 0.2
        max_tokens = $MaximumTokens
        stream = $false
    } | ConvertTo-Json -Depth 20

    $request = [System.Net.HttpWebRequest]::Create($ModelConfig.Endpoint)
    $request.Method = 'POST'
    $request.AllowAutoRedirect = $false
    $request.ContentType = 'application/json; charset=utf-8'
    $request.Accept = 'application/json'
    $request.Headers.Add('Authorization', "Bearer $($ModelConfig.ApiKey)")
    $request.Timeout = 120000
    $request.ReadWriteTimeout = 120000
    $requestBytes = [System.Text.Encoding]::UTF8.GetBytes($requestBody)
    $request.ContentLength = $requestBytes.Length
    $requestStream = $null
    $response = $null
    try {
        $requestStream = $request.GetRequestStream()
        $requestStream.Write($requestBytes, 0, $requestBytes.Length)
        $requestStream.Dispose()
        $requestStream = $null
        $response = [System.Net.HttpWebResponse]$request.GetResponse()
        $responseReader = New-Object -TypeName System.IO.StreamReader -ArgumentList @(
            $response.GetResponseStream(),
            [System.Text.Encoding]::UTF8,
            $true
        )
        try {
            $responseBody = $responseReader.ReadToEnd()
        }
        finally {
            $responseReader.Dispose()
        }
    }
    catch {
        if ($_.Exception.Response) {
            $statusCode = [int]$_.Exception.Response.StatusCode
            throw "模型 API 请求失败（HTTP $statusCode）。请检查密钥、模型名称、配额和接口兼容性。"
        }
        throw "无法连接模型 API：$($_.Exception.Message)"
    }
    finally {
        if ($requestStream) {
            $requestStream.Dispose()
        }
        if ($response) {
            $response.Close()
        }
    }

    try {
        $responseData = ConvertFrom-Json -InputObject $responseBody -ErrorAction Stop
    }
    catch {
        throw '模型 API 返回的 UTF-8 JSON 无法解析。'
    }

    return Get-ModelResponseText $responseData
}

function Get-SpeechApiKey {
    param([object] $Payload)

    $apiKey = ([string]$Payload.apiKey).Trim()
    if ([string]::IsNullOrWhiteSpace($apiKey) -or $apiKey.Length -gt 4096 -or $apiKey -match '[\x00-\x1F\x7F]') {
        throw '请填写有效的星辰 MaaS API Key。'
    }
    return $apiKey
}

function Get-SpeechResultText {
    param(
        [object] $Data,
        [int] $Depth = 0
    )

    if ($Depth -gt 8 -or $null -eq $Data) {
        return ''
    }
    if ($Data -is [string]) {
        return $Data.Trim()
    }
    if ($Data -is [Array]) {
        $parts = @()
        foreach ($item in $Data) {
            $part = Get-SpeechResultText -Data $item -Depth ($Depth + 1)
            if (-not [string]::IsNullOrWhiteSpace($part)) {
                $parts += $part
            }
        }
        return ($parts -join "`n").Trim()
    }
    if (-not $Data.PSObject) {
        return ''
    }

    foreach ($name in @(
        'text', 'transcript', 'transcription', 'sentence', 'sentence_text', 'result_text',
        'transcript_text', 'sentenceText', 'resultText', 'texts', 'asr_result', 'asr_text',
        'asrResult', 'recognitionResult', 'rawText', 'content', 'output_text',
        'recognized_text', 'recognition_text', 'recognizedText', 'textResult',
        'sentenceInfo', 'sentence_info', 'utterance', 'utterances', 'resultData'
    )) {
        $property = $Data.PSObject.Properties[$name]
        if ($property -and $property.Value -is [string] -and -not [string]::IsNullOrWhiteSpace($property.Value)) {
            return $property.Value.Trim()
        }
    }
    $metadataNames = @(
        'code', 'message', 'msg', 'status', 'success', 'error', 'requestId', 'taskId',
        'timestamp', 'duration', 'audio', 'audioData', 'audio_data', 'file', 'fileLink',
        'file_link', 'url', 'link', 'format', 'language', 'model'
    )
    foreach ($property in $Data.PSObject.Properties) {
        if ($metadataNames -contains $property.Name) {
            continue
        }
        $text = Get-SpeechResultText -Data $property.Value -Depth ($Depth + 1)
        if (-not [string]::IsNullOrWhiteSpace($text)) {
            return $text
        }
    }
    return ''
}

function Invoke-ShortSpeechRecognition {
    param(
        [string] $AudioData,
        [string] $ApiKey
    )

    if ([string]::IsNullOrWhiteSpace($AudioData) -or $AudioData.Length -gt 4194304 -or
        $AudioData -notmatch '^[A-Za-z0-9+/]*={0,2}$') {
        throw '音频数据无效或超过 4 MB 限制。'
    }
    try {
        $audioBytes = [Convert]::FromBase64String($AudioData)
    }
    catch {
        throw '音频数据不是有效的 Base64。'
    }
    if ($audioBytes.Length -eq 0) {
        throw '音频数据不能为空。'
    }
    if ($audioBytes.Length -gt 3145728) {
        [Array]::Clear($audioBytes, 0, $audioBytes.Length)
        throw '音频文件超过短语音识别接口的大小限制。'
    }

    $requestBody = @{
        req_id = [Guid]::NewGuid().ToString()
        audio_data = $AudioData
        sample_rate = 16000
    } | ConvertTo-Json -Compress
    $request = [System.Net.HttpWebRequest]::Create('https://api-maas.teleai.com.cn/aipaas/voice/v1/asr/short')
    $request.Method = 'POST'
    $request.AllowAutoRedirect = $false
    $request.ContentType = 'application/json; charset=utf-8'
    $request.Accept = 'application/json'
    $request.Headers.Add('Authorization', "Bearer $ApiKey")
    $request.Timeout = 120000
    $request.ReadWriteTimeout = 120000
    $requestBytes = [System.Text.Encoding]::UTF8.GetBytes($requestBody)
    $request.ContentLength = $requestBytes.Length
    $requestStream = $null
    $response = $null
    try {
        $requestStream = $request.GetRequestStream()
        $requestStream.Write($requestBytes, 0, $requestBytes.Length)
        $requestStream.Dispose()
        $requestStream = $null
        $response = [System.Net.HttpWebResponse]$request.GetResponse()
        $responseReader = New-Object -TypeName System.IO.StreamReader -ArgumentList @(
            $response.GetResponseStream(),
            [System.Text.Encoding]::UTF8,
            $true
        )
        try {
            $responseBody = $responseReader.ReadToEnd()
        }
        finally {
            $responseReader.Dispose()
        }
    }
    catch {
        if ($_.Exception.Response) {
            $errorResponse = $_.Exception.Response
            $statusCode = [int]$errorResponse.StatusCode
            $errorResponse.Close()
            throw "语音识别 API 请求失败（HTTP $statusCode）。"
        }
        throw "无法连接语音识别 API：$($_.Exception.Message)"
    }
    finally {
        if ($requestStream) { $requestStream.Dispose() }
        if ($response) { $response.Close() }
        [Array]::Clear($audioBytes, 0, $audioBytes.Length)
        [Array]::Clear($requestBytes, 0, $requestBytes.Length)
    }

    try {
        $responseData = ConvertFrom-Json -InputObject $responseBody -ErrorAction Stop
    }
    catch {
        throw '语音识别 API 返回了无法解析的 JSON。'
    }
    if ($responseData -and $responseData.PSObject.Properties['code']) {
        $apiCode = 0
        if (-not [int]::TryParse([string]$responseData.code, [ref]$apiCode)) {
            throw '语音识别 API 返回了无效状态码。'
        }
        if ($apiCode -ne 10000) {
            $apiMessage = ([string]$responseData.message).Trim()
            if ([string]::IsNullOrWhiteSpace($apiMessage)) {
                throw "语音识别 API 返回错误（$apiCode）。"
            }
            throw "语音识别 API 返回错误（$apiCode）：$apiMessage"
        }
    }
    $text = Get-SpeechResultText -Data $responseData
    if ($text -match '^(?i:required parameter invalid)$') {
        throw '语音识别 API 返回错误：Required parameter invalid。'
    }
    if ([string]::IsNullOrWhiteSpace($text)) {
        $fieldNames = @()
        if ($responseData -and $responseData.PSObject) {
            $fieldNames = @($responseData.PSObject.Properties.Name)
        }
        if ($fieldNames.Count -gt 0) {
            throw "语音识别 API 响应中没有可显示的识别文本（响应字段：$($fieldNames -join ', ')）。"
        }
        throw '语音识别 API 响应中没有可显示的识别文本。'
    }
    return $text
}

function Invoke-Api {
    param([System.Net.HttpListenerContext] $Context)

    $path = $Context.Request.Url.AbsolutePath
    $method = $Context.Request.HttpMethod.ToUpperInvariant()
    $requestLanguage = Get-RequestLanguage -Request $Context.Request
    if (-not $path.StartsWith('/api/')) {
        return $false
    }

    $authorization = $Context.Request.Headers['Authorization']
    $providedPassword = ''
    if ($authorization -match '^Bearer (.+)$') {
        $providedPassword = $Matches[1]
    }
    if (-not [string]::Equals($providedPassword, $script:AppPassword, [System.StringComparison]::Ordinal)) {
        $errorMessage = Get-LocalizedApiError -Message '访问密码错误或登录已失效。' -Language $requestLanguage
        Send-Json -Context $Context -StatusCode 401 -Value @{ error = $errorMessage }
        return $true
    }

    if ($path -eq '/api/session' -and $method -eq 'POST') {
        Send-Json -Context $Context -StatusCode 200 -Value @{ authenticated = $true }
        return $true
    }

    if ($path -eq '/api/cases' -and $method -eq 'GET') {
        Send-Json -Context $Context -StatusCode 200 -Value @{ cases = @(Read-Cases) }
        return $true
    }

    if ($path -eq '/api/cases' -and $method -eq 'POST') {
        $payload = Read-RequestJson $Context.Request
        $record = Get-CaseRecord $payload
        $cases = @(Read-Cases)
        if ([string]::IsNullOrWhiteSpace($record.id)) {
            $record.id = [Guid]::NewGuid().ToString()
            $record | Add-Member -NotePropertyName createdAt -NotePropertyValue ([DateTime]::UtcNow.ToString('o'))
            $record | Add-Member -NotePropertyName analysis -NotePropertyValue ''
            $record | Add-Member -NotePropertyName review -NotePropertyValue $null
            $updatedCases = @($cases) + @($record)
        }
        else {
            try {
                $record.id = ([Guid]::Parse($record.id)).ToString()
            }
            catch {
                throw '案件编号无效。'
            }
            $existing = Get-CaseById $cases $record.id
            if (-not $existing) {
                throw '要更新的案件不存在，请重新载入案件列表。'
            }
            if (-not $Payload.PSObject.Properties['planItems']) {
                $record.planItems = @($existing.planItems)
            }
            if (-not $Payload.PSObject.Properties['analysisLanguage']) {
                $record.analysisLanguage = if ($existing.analysisLanguage -eq 'en') { 'en' } else { 'zh-CN' }
            }
            $record | Add-Member -NotePropertyName createdAt -NotePropertyValue $existing.createdAt
            $record | Add-Member -NotePropertyName analysis -NotePropertyValue $existing.analysis
            $record | Add-Member -NotePropertyName review -NotePropertyValue $existing.review
            $updatedCases = @($cases | ForEach-Object { if ($_.id -eq $record.id) { $record } else { $_ } })
        }
        $record | Add-Member -NotePropertyName updatedAt -NotePropertyValue ([DateTime]::UtcNow.ToString('o'))
        Write-Cases $updatedCases
        Send-Json -Context $Context -StatusCode 200 -Value @{ case = $record }
        return $true
    }

    if ($path -match '^/api/cases/([0-9a-fA-F-]{36})$' -and $method -eq 'DELETE') {
        $id = $Matches[1]
        $cases = @(Read-Cases)
        $existing = Get-CaseById $cases $id
        if (-not $existing) {
            throw '案件不存在。'
        }
        $remaining = @($cases | Where-Object { $_.id -ne $id })
        Write-Cases $remaining
        Send-Json -Context $Context -StatusCode 200 -Value @{ deleted = $true }
        return $true
    }

    if ($path -eq '/api/analyze' -and $method -eq 'POST') {
        $payload = Read-RequestJson $Context.Request
        $modelConfig = Get-ModelRequestConfig $payload
        try {
            $caseId = ([Guid]::Parse([string]$payload.caseId)).ToString()
        }
        catch {
            throw '案件编号无效，请先保存案件。'
        }
        $cases = @(Read-Cases)
        $case = Get-CaseById $cases $caseId
        if (-not $case) {
            throw '案件不存在，请先保存案件。'
        }
        $prompt = Get-CasePrompt -Case $case -Language $requestLanguage
        $modelResponse = Invoke-ModelChatCompletion -Prompt $prompt -MaximumTokens 8000 -ModelConfig $modelConfig
        Assert-ModelResponseLanguage -Text $modelResponse -Language $requestLanguage -Kind 'analysis'
        $analysisResult = Convert-AiAnalysisResponse -Text $modelResponse -Language $requestLanguage
        $case.analysis = $analysisResult.analysis
        $case.planItems = @($analysisResult.planItems)
        if ($case.PSObject.Properties['analysisLanguage']) {
            $case.analysisLanguage = $requestLanguage
        }
        else {
            $case | Add-Member -NotePropertyName analysisLanguage -NotePropertyValue $requestLanguage
        }
        $case.updatedAt = [DateTime]::UtcNow.ToString('o')
        Write-Cases $cases
        Send-Json -Context $Context -StatusCode 200 -Value @{
            analysis = $analysisResult.analysis
            planItems = @($analysisResult.planItems)
            planWarning = $analysisResult.planWarning
            analysisLanguage = $requestLanguage
        }
        return $true
    }

    if ($path -eq '/api/review' -and $method -eq 'POST') {
        $payload = Read-RequestJson $Context.Request
        $modelConfig = Get-ModelRequestConfig $payload
        try {
            $caseId = ([Guid]::Parse([string]$payload.caseId)).ToString()
        }
        catch {
            throw '案件编号无效，请先保存案件。'
        }
        $cases = @(Read-Cases)
        $case = Get-CaseById $cases $caseId
        if (-not $case) {
            throw '案件不存在，请先保存案件。'
        }
        $transcript = Get-ValidatedText $payload 'transcript' 20000
        $resultText = Get-ValidatedText $payload 'result' 8000
        $followUp = Get-ValidatedText $payload 'followUp' 5000
        if ([string]::IsNullOrWhiteSpace($transcript) -and [string]::IsNullOrWhiteSpace($resultText)) {
            throw '请至少填写对话记录或调解结果。'
        }

        $prompt = Get-ReviewPrompt -Case $case -Transcript $transcript -Result $resultText -FollowUp $followUp -Language $requestLanguage
        $summary = Invoke-ModelChatCompletion -Prompt $prompt -MaximumTokens 8000 -ModelConfig $modelConfig
        Assert-ModelResponseLanguage -Text $summary -Language $requestLanguage -Kind 'review'
        $case.review = [PSCustomObject]@{
            transcript = $transcript
            result = $resultText
            followUp = $followUp
            summary = $summary
            language = $requestLanguage
        }
        $case.updatedAt = [DateTime]::UtcNow.ToString('o')
        Write-Cases $cases
        Send-Json -Context $Context -StatusCode 200 -Value @{ summary = $summary; language = $requestLanguage }
        return $true
    }

    if ($path -eq '/api/speech/recognize' -and $method -eq 'POST') {
        $payload = Read-RequestJson $Context.Request
        $apiKey = Get-SpeechApiKey -Payload $payload
        $audioData = [string]$payload.audio_data
        $recognizedText = Invoke-ShortSpeechRecognition -AudioData $audioData -ApiKey $apiKey
        Send-Json -Context $Context -StatusCode 200 -Value @{ text = $recognizedText }
        return $true
    }

    if ($path -eq '/api/speech/translate' -and $method -eq 'POST') {
        $payload = Read-RequestJson $Context.Request
        $apiKey = Get-SpeechApiKey -Payload $payload
        $text = ([string]$payload.text).Trim()
        if ([string]::IsNullOrWhiteSpace($text) -or $text.Length -gt 20000) {
            throw '待翻译文本不能为空且不能超过 20,000 个字符。'
        }
        $translationConfig = @{
            ApiKey = $apiKey
            Model = 'Xing4.1-Preview'
            Endpoint = [Uri]'https://api-maas.teleai.com.cn/v1/chat/completions'
        }
        $prompt = "Translate the following speech-recognition transcript into natural English. Preserve the meaning and speaker intent, do not add details, and return only the translation text.`n`n$text"
        $translation = Invoke-ModelChatCompletion -Prompt $prompt -MaximumTokens 4000 -ModelConfig $translationConfig
        Send-Json -Context $Context -StatusCode 200 -Value @{ text = $translation }
        return $true
    }

    $errorMessage = Get-LocalizedApiError -Message '未找到此 API 路径。' -Language $requestLanguage
    Send-Json -Context $Context -StatusCode 404 -Value @{ error = $errorMessage }
    return $true
}

$prefix = $env:MEDIATION_PREFIX
if ([string]::IsNullOrWhiteSpace($prefix)) {
    $prefix = 'http://+:8765/'
}
if (-not $prefix.EndsWith('/')) {
    $prefix += '/'
}

$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add($prefix)
try {
    $listener.Start()
}
catch {
    throw "无法监听 $prefix。若使用通配地址，请以管理员权限配置 URL ACL（netsh http add urlacl）。原始错误：$($_.Exception.Message)"
}

Write-Host "调解助手已启动：$prefix"
Write-Host 'HTTP 仅供虚构测试数据使用；不要在未配置 HTTPS 前录入真实案件资料。'
Write-Host '按 Ctrl+C 停止服务。'

try {
    while ($listener.IsListening) {
        $context = $listener.GetContext()
        try {
            $handled = Invoke-Api $context
            if (-not $handled) {
                $requestedPath = $context.Request.Url.AbsolutePath
                if ($requestedPath -notin @('/', '/index.html', '/speech', '/speech.html')) {
                    $errorMessage = Get-LocalizedApiError -Message '未找到此页面。' -Language (Get-RequestLanguage $context.Request)
                    Send-Json -Context $context -StatusCode 404 -Value @{ error = $errorMessage }
                    continue
                }
                $pageName = if ($requestedPath -in @('/speech', '/speech.html')) { 'speech.html' } else { 'index.html' }
                $pagePath = Join-Path $script:RootPath $pageName
                if (-not (Test-Path -LiteralPath $pagePath)) {
                    $errorMessage = Get-LocalizedApiError -Message "找不到 $pageName。" -Language (Get-RequestLanguage $context.Request)
                    Send-Json -Context $context -StatusCode 500 -Value @{ error = $errorMessage }
                    continue
                }
                $bytes = [System.IO.File]::ReadAllBytes($pagePath)
                Send-Response -Context $context -StatusCode 200 -Bytes $bytes -ContentType 'text/html; charset=utf-8'
            }
        }
        catch {
            $rawMessage = $_.Exception.Message
            Write-Warning $rawMessage
            $message = Get-LocalizedApiError -Message $rawMessage -Language (Get-RequestLanguage $context.Request)
            $statusCode = 400
            if ($rawMessage.StartsWith('无法解析模型 API 域名；') -or $rawMessage.StartsWith('模型 API 地址解析到了')) {
                $statusCode = 400
            }
            elseif ($rawMessage.StartsWith('模型 API 请求失败（') -or $rawMessage.StartsWith('无法连接模型 API：') -or
                $rawMessage.StartsWith('语音识别 API 请求失败（') -or $rawMessage.StartsWith('无法连接语音识别 API：')) {
                $statusCode = 502
            }
            elseif ($rawMessage.StartsWith('语音识别 API')) {
                $statusCode = 502
            }
            elseif ($rawMessage.StartsWith('模型 API')) {
                $statusCode = 503
            }
            try {
                Send-Json -Context $context -StatusCode $statusCode -Value @{ error = $message }
            }
            catch {
                $context.Response.Abort()
            }
        }
    }
}
finally {
    $listener.Stop()
    $listener.Close()
}
