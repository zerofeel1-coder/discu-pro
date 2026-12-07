param()

$ErrorActionPreference = 'Stop'
$script:RootPath = $PSScriptRoot
$script:DataDirectory = Join-Path $script:RootPath 'data'
$script:DataPath = Join-Path $script:DataDirectory 'cases.json'
$script:ServiceSecretsDirectory = Join-Path $env:ProgramData 'DiscuProMediation'
$script:MaxBodyLength = 2097152
$script:AppPassword = $env:MEDIATION_APP_PASSWORD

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
    }
}

function Get-PlanItemsFromText {
    param([string] $Text)

    $items = @()
    $inPlanSection = $false
    foreach ($line in ($Text -split "`r?`n")) {
        if (-not $inPlanSection) {
            if ($line -match '^\s*(?:七|7)[、.．]\s*.*(?:工作安排|下一步清单|工作清单)') {
                $inPlanSection = $true
            }
            continue
        }
        if ($line -match '^\s*(?:八|8)[、.．]') {
            break
        }
        if ($line -match '^\s*(?:[-*•]|\d+[、.．)])\s*(.+?)\s*$') {
            $title = $Matches[1].Trim()
            if (-not [string]::IsNullOrWhiteSpace($title)) {
                $items += [PSCustomObject]@{
                    title = $title
                    owner = '待确认'
                    due = '待确认'
                    details = '请核对事项并补充完成标准。'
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
    param([string] $Text)

    $analysis = $Text.Trim()
    $planItems = @()
    $planWarning = ''

    if ($analysis.StartsWith('{')) {
        $structured = $null
        try {
            $structured = ConvertFrom-Json -InputObject $analysis -ErrorAction Stop
        }
        catch {
            $planWarning = '模型返回的 JSON 格式未通过校验；已尝试从普通文本中提取工作安排。'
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
                    $planWarning = '模型工作安排中的字段格式不合格；已尝试从分析正文提取工作清单。'
                }
                if ($planItems.Count -gt 0) {
                    return [PSCustomObject]@{
                        analysis = $analysis
                        planItems = $planItems
                        planWarning = ''
                    }
                }
                if ([string]::IsNullOrWhiteSpace($planWarning)) {
                    $planWarning = '模型没有提供结构化工作安排；分析正文已保留，请手动新增事项。'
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
            $planWarning = '模型返回的工作安排格式未通过校验；已尝试从普通文本中提取。'
        }
        $analysis = [System.Text.RegularExpressions.Regex]::Replace($analysis, $pattern, '').Trim()
    }

    if ($planItems.Count -eq 0) {
        $planItems = @(Get-PlanItemsFromText $analysis)
        if ($planItems.Count -gt 0) {
            $planWarning = '已从文本工作清单提取事项；请补充或核对负责人、时间和完成标准。'
        }
        elseif ([string]::IsNullOrWhiteSpace($planWarning)) {
            $planWarning = '模型未返回可识别的工作安排；分析正文已保留，请手动新增事项。'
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
    param([object] $Case)

    $caseJson = ConvertTo-Json -InputObject $Case -Depth 20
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
        [string] $FollowUp
    )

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

function Invoke-Api {
    param([System.Net.HttpListenerContext] $Context)

    $path = $Context.Request.Url.AbsolutePath
    $method = $Context.Request.HttpMethod.ToUpperInvariant()
    if (-not $path.StartsWith('/api/')) {
        return $false
    }

    $authorization = $Context.Request.Headers['Authorization']
    $providedPassword = ''
    if ($authorization -match '^Bearer (.+)$') {
        $providedPassword = $Matches[1]
    }
    if (-not [string]::Equals($providedPassword, $script:AppPassword, [System.StringComparison]::Ordinal)) {
        Send-Json -Context $Context -StatusCode 401 -Value @{ error = '访问密码错误或登录已失效。' }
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
        $modelResponse = Invoke-ModelChatCompletion -Prompt (Get-CasePrompt $case) -MaximumTokens 8000 -ModelConfig $modelConfig
        $analysisResult = Convert-AiAnalysisResponse -Text $modelResponse
        $case.analysis = $analysisResult.analysis
        $case.planItems = @($analysisResult.planItems)
        $case.updatedAt = [DateTime]::UtcNow.ToString('o')
        Write-Cases $cases
        Send-Json -Context $Context -StatusCode 200 -Value @{
            analysis = $analysisResult.analysis
            planItems = @($analysisResult.planItems)
            planWarning = $analysisResult.planWarning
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

        $case.review = [PSCustomObject]@{
            transcript = $transcript
            result = $resultText
            followUp = $followUp
            summary = ''
        }
        $case.updatedAt = [DateTime]::UtcNow.ToString('o')
        Write-Cases $cases

        $prompt = Get-ReviewPrompt -Case $case -Transcript $transcript -Result $resultText -FollowUp $followUp
        $summary = Invoke-ModelChatCompletion -Prompt $prompt -MaximumTokens 8000 -ModelConfig $modelConfig
        $case.review.summary = $summary
        $case.updatedAt = [DateTime]::UtcNow.ToString('o')
        Write-Cases $cases
        Send-Json -Context $Context -StatusCode 200 -Value @{ summary = $summary }
        return $true
    }

    Send-Json -Context $Context -StatusCode 404 -Value @{ error = '未找到此 API 路径。' }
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
                if ($requestedPath -ne '/' -and $requestedPath -ne '/index.html') {
                    Send-Json -Context $context -StatusCode 404 -Value @{ error = '未找到此页面。' }
                    continue
                }
                $indexPath = Join-Path $script:RootPath 'index.html'
                if (-not (Test-Path -LiteralPath $indexPath)) {
                    Send-Json -Context $context -StatusCode 500 -Value @{ error = '找不到 index.html。' }
                    continue
                }
                $bytes = [System.IO.File]::ReadAllBytes($indexPath)
                Send-Response -Context $context -StatusCode 200 -Bytes $bytes -ContentType 'text/html; charset=utf-8'
            }
        }
        catch {
            $message = $_.Exception.Message
            Write-Warning $message
            $statusCode = 400
            if ($message.StartsWith('无法解析模型 API 域名；') -or $message.StartsWith('模型 API 地址解析到了')) {
                $statusCode = 400
            }
            elseif ($message.StartsWith('模型 API 请求失败（') -or $message.StartsWith('无法连接模型 API：')) {
                $statusCode = 502
            }
            elseif ($message.StartsWith('模型 API')) {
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
