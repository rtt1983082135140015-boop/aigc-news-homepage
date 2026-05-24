# 从公开 RSS 拉取 AIGC 相关资讯，写入 data/news.json
# 自动调用 Python 翻译脚本生成中文摘要

$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent

$outFile = Join-Path $root "data\news.json"
$maxPerFeed = 8
$maxTotal = 24

# Category auto-classification: ordered rules (first match wins)
$categoryRules = @(
    @{
        Category = "大模型"
        Patterns = @(
            "\bgpt\b", "\bclaude\b", "\bgemini\b", "\bllama\b", "\bmistral\b",
            "\bqwen\b", "\bdeepseek\b", "\bllm\b", "transformer",
            "diffusion model", "language model", "foundation model",
            "大模型", "语言模型", "多模态", "文生图", "文生视频", "基座模型",
            "\bnemotron\b", "\bolmo\b", "\bcodex\b"
        )
    },
    @{
        Category = "AI工具"
        Patterns = @(
            "\bcopilot\b", "\bcursor\b", "\bplugin\b", "\bframework\b",
            "\bapi\b", "\bsdk\b", "code review", "code generation",
            "coding agent", "\bpaddleocr\b", "\breranker\b",
            "工具", "插件", "平台", "框架", "编程助手", "代码生成", "代码审查"
        )
    },
    @{
        Category = "行业动态"
        Patterns = @(
            "\bpolicy\b", "\bregulation\b", "\bgovernment\b", "\bethics\b",
            "\bsafety\b", "\bprivacy\b", "\bpartnership\b", "\bfunding\b",
            "\bipo\b", "\bacquisition\b", "\binvestment\b",
            "监管", "政策", "法规", "融资", "投资", "上市", "合作", "落地", "发布"
        )
    },
    @{
        Category = "学术研究"
        Patterns = @(
            "\bresearch\b", "\bpaper\b", "\bbenchmark\b", "\bnovel\b",
            "\barchitecture\b", "\btechnique\b", "\baccuracy\b",
            "\bconjecture\b", "\bmathematics\b", "chemical compound",
            "研究", "论文", "实验", "算法", "架构", "方法", "数据集"
        )
    },
    @{
        Category = "开源项目"
        Patterns = @(
            "open.source", "\bgithub\b", "\brepository\b", "\brelease\b",
            "model release", "model family", "community",
            "开源", "社区", "仓库", "贡献"
        )
    },
    @{
        Category = "商业应用"
        Patterns = @(
            "\bbusiness\b", "\benterprise\b", "\brevenue\b", "\bmarket\b",
            "\bcustomer\b", "\bproduct\b", "\bworkflow\b",
            "\bhealthcare\b", "\beducation\b", "\bprocurement\b",
            "商业", "企业", "收入", "市场", "客户", "产品", "服务"
        )
    }
)

$feeds = @(
    @{ Name = "Hugging Face Blog"; Url = "https://huggingface.co/blog/feed.xml" },
    @{ Name = "OpenAI Blog"; Url = "https://openai.com/news/rss.xml" },
    @{ Name = "MIT News — AI"; Url = "https://news.mit.edu/rss/topic/artificial-intelligence2" },
    @{ Name = "arXiv cs.AI"; Url = "https://rss.arxiv.org/rss/cs.AI" },
    @{ Name = "TechCrunch AI"; Url = "https://techcrunch.com/category/artificial-intelligence/feed/" }
)

function Get-XmlText {
    param($Node)
    if ($null -eq $Node) { return "" }
    if ($Node -is [string]) { return $Node }
    if ($Node.InnerText) { return $Node.InnerText.Trim() }
    return ([string]$Node).Trim()
}

function Strip-Html {
    param([string]$Html)
    if (-not $Html) { return "" }
    $text = $Html -replace '<br\s*/?>', ' ' -replace '<p[^>]*>', ' ' -replace '</p>', ' '
    $text = $text -replace '<[^>]+>', ' '
    $text = $text -replace '&amp;', '&' -replace '&lt;', '<' -replace '&gt;', '>' -replace '&quot;', '"' -replace '&#039;', "'" -replace '&nbsp;', ' '
    $text = $text -replace '\s+', ' ' -replace '^\s+', '' -replace '\s+$', ''
    return $text
}

function Get-Category {
    param([string]$Title, [string]$Summary, [string]$Source)
    $text = "$Title $Summary".ToLowerInvariant()

    foreach ($rule in $categoryRules) {
        $cat = $rule.Category
        foreach ($p in $rule.Patterns) {
            if ($text -match $p) { return $cat }
        }
    }

    # Phase 2: source-based fallback
    switch ($Source) {
        "Hugging Face Blog" { return "开源项目" }
        "OpenAI Blog"       { return "大模型" }
        "MIT News — AI"     { return "学术研究" }
        "arXiv cs.AI"       { return "学术研究" }
        "TechCrunch AI"     { return "行业动态" }
        default             { return "行业动态" }
    }
}

function Get-RssItems {
    param([string]$Url, [string]$SourceName)

    try {
        $response = Invoke-WebRequest -Uri $Url -UseBasicParsing -TimeoutSec 30
        $xml = [xml]$response.Content
    } catch {
        Write-Warning "skip $SourceName : $($_.Exception.Message)"
        return @()
    }

    $items = @()
    $nodes = $xml.rss.channel.item
    if (-not $nodes) { $nodes = $xml.feed.entry }

    foreach ($node in ($nodes | Select-Object -First $maxPerFeed)) {
        $title = Get-XmlText $node.title
        $link = Get-XmlText $node.link
        if (-not $link -and $node.link -and $node.link.href) { $link = $node.link.href }
        if (-not $link -and $node.id) { $link = Get-XmlText $node.id }

        $summary = ""
        # 在 ChildNodes 中查找 content:encoded (namespace http://purl.org/rss/1.0/modules/content/)
        foreach ($child in $node.ChildNodes) {
            if ($child.LocalName -eq "encoded") {
                $summary = Strip-Html $child.InnerText
                break
            }
        }
        if (-not $summary) { $summary = Strip-Html (Get-XmlText $node.description) }
        if (-not $summary) { $summary = Strip-Html (Get-XmlText $node.summary) }
        if (-not $summary) { $summary = Strip-Html (Get-XmlText $node.content) }

        if ($summary.Length -gt 400) {
            $lp = $summary.Substring(0, 380).LastIndexOf('. ')
            if ($lp -gt 200) { $summary = $summary.Substring(0, $lp + 1) }
            else { $summary = $summary.Substring(0, 397) + "..." }
        }

        $pub = Get-XmlText $node.pubDate
        if (-not $pub) { $pub = Get-XmlText $node.published }
        if (-not $pub) { $pub = Get-XmlText $node.updated }

        $iso = $null
        if ($pub) {
            try { $iso = ([DateTime]$pub).ToUniversalTime().ToString("o") } catch {}
        }

        if (-not $title) { continue }

        $item = New-Object PSObject
        $item | Add-Member -NotePropertyName "title" -NotePropertyValue ($title -replace '\s+', ' ').Trim()
        $item | Add-Member -NotePropertyName "summary" -NotePropertyValue $summary
        $item | Add-Member -NotePropertyName "summaryCn" -NotePropertyValue ""
        $item | Add-Member -NotePropertyName "link" -NotePropertyValue $link
        $item | Add-Member -NotePropertyName "source" -NotePropertyValue $SourceName
        $item | Add-Member -NotePropertyName "published" -NotePropertyValue $iso
        $item | Add-Member -NotePropertyName "category" -NotePropertyValue (Get-Category -Title $title -Summary $summary -Source $SourceName)
        $items += $item
    }
    return @($items)
}

Write-Host "fetching from $($feeds.Count) RSS sources..." -ForegroundColor Cyan

$all = [System.Collections.Generic.List[object]]::new()
foreach ($feed in $feeds) {
    $batch = @(Get-RssItems -Url $feed.Url -SourceName $feed.Name)
    if ($batch.Count -gt 0) { $all.AddRange($batch) }
}

$sorted = $all |
    Sort-Object { if ($_.published) { $_.published } else { "1970-01-01" } } -Descending |
    Select-Object -First $maxTotal

Write-Host "fetched $($all.Count), selected $($sorted.Count)" -ForegroundColor Green

$payload = @{
    updatedAt = (Get-Date).ToUniversalTime().ToString("o")
    items     = @($sorted)
}

$dir = Split-Path $outFile -Parent
if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }

$json = $payload | ConvertTo-Json -Depth 6
[System.IO.File]::WriteAllText($outFile, $json, [System.Text.UTF8Encoding]::new($false))

# call Python translator
$ts = Join-Path $PSScriptRoot "translate-news.py"
if (Test-Path $ts) {
    Write-Host "calling Python translator..." -ForegroundColor Cyan
    try {
        python $ts $outFile 2>&1 | ForEach-Object { Write-Host $_ }
        if ($LASTEXITCODE -ne 0) { Write-Warning "translator exit code: $LASTEXITCODE" }
    } catch {
        Write-Warning "translator failed: $($_.Exception.Message)"
    }
    if (Test-Path $outFile) {
        $json = [System.IO.File]::ReadAllText($outFile, [System.Text.UTF8Encoding]::new($false))
    }
} else {
    Write-Warning "translate-news.py not found, skip translation"
}

# generate JS file for file:// compat
$jsFile = Join-Path $dir "news.js"
$jsContent = "window.__AIGC_NEWS__ = $json;"
[System.IO.File]::WriteAllText($jsFile, $jsContent, [System.Text.UTF8Encoding]::new($false))
Write-Host "done: $($sorted.Count) items -> $outFile + news.js" -ForegroundColor Green
