# Builds the whole static site (English at /, Norwegian at /no/) into ./_site
# Usage:  ./build.ps1                     (uses today's date, UTC)
#         ./build.ps1 -Today 2027-07-01   (pretend it is another day, for testing)
# All visible text lives in lang/*.json; holidays live in events*.json.
param([string]$Today = '', [string]$Out = '_site')
$ErrorActionPreference = 'Stop'

$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$inv  = [Globalization.CultureInfo]::InvariantCulture
$utf8 = New-Object System.Text.UTF8Encoding($false)
$languages = @('lang/en.json', 'lang/no.json')

# ---------- helpers ----------
function Read-JsonFile($name) { [IO.File]::ReadAllText((Join-Path $here $name), $utf8) | ConvertFrom-Json }
function Read-List($name) {
    # (Windows PowerShell 5.1 returns a JSON array as one object, so unroll it explicitly)
    $list = New-Object System.Collections.ArrayList
    foreach ($e in (Read-JsonFile $name)) { foreach ($x in $e) { [void]$list.Add($x) } }
    return ,$list
}
function Enc($s) { ([string]$s).Replace('&', '&amp;').Replace('<', '&lt;').Replace('>', '&gt;').Replace('"', '&quot;') }
function Cap($s) { $s = [string]$s; if ($s.Length -eq 0) { return $s }; $s.Substring(0, 1).ToUpper() + $s.Substring(1) }
function IsoDate($d) { $d.ToString('yyyy-MM-dd', $inv) }
# Fill {tokens} in a text. NB: hashtable keys ignore case, so use distinct names (name / cname).
function T([string]$s, $vals) { foreach ($k in $vals.Keys) { $s = $s.Replace('{' + $k + '}', [string]$vals[$k]) }; return $s }
function FmtDate($d, [string]$pattern) {
    T $pattern @{ dow = $L.days[[int]$d.DayOfWeek]; d = $d.Day; month = $L.months[$d.Month - 1]; mon = $L.monthsShort[$d.Month - 1]; yyyy = $d.Year }
}
function Pl($n, $one, $many) { if ($n -eq 1) { "$n $one" } else { "$n $many" } }
function Days($n) { Pl $n $L.unit.day $L.unit.days }

$config = Read-JsonFile 'site.config.json'
$base   = ([string]$config.baseUrl).TrimEnd('/')
$site   = [string]$config.siteName

if ($Today) { $now = [DateTime]::ParseExact($Today, 'yyyy-MM-dd', $inv) } else { $now = [DateTime]::UtcNow.Date }

$outDir = Join-Path $here $Out
if (Test-Path $outDir) { Remove-Item -Recurse -Force $outDir }
New-Item -ItemType Directory -Force $outDir | Out-Null
$script:pages = New-Object System.Collections.ArrayList

# ---------- date rules ----------
function Get-NthWeekday([int]$y, [int]$m, [string]$wd, [int]$n) {
    $dow = [DayOfWeek]$wd
    if ($n -gt 0) {
        $d = [DateTime]::new($y, $m, 1)
        while ($d.DayOfWeek -ne $dow) { $d = $d.AddDays(1) }
        return $d.AddDays(7 * ($n - 1))
    }
    $d = [DateTime]::new($y, $m, 1).AddMonths(1).AddDays(-1)
    while ($d.DayOfWeek -ne $dow) { $d = $d.AddDays(-1) }
    return $d
}

function Get-Easter([int]$y) {
    # Anonymous Gregorian algorithm
    $a = $y % 19; $b = [int][math]::Floor($y / 100); $c = $y % 100
    $d = [int][math]::Floor($b / 4); $e = $b % 4
    $f = [int][math]::Floor(($b + 8) / 25); $g = [int][math]::Floor(($b - $f + 1) / 3)
    $h = (19 * $a + $b - $d - $g + 15) % 30
    $i = [int][math]::Floor($c / 4); $k = $c % 4
    $l = (32 + 2 * $e + 2 * $i - $h - $k) % 7
    $m = [int][math]::Floor(($a + 11 * $h + 22 * $l) / 451)
    $month = [int][math]::Floor(($h + $l - 7 * $m + 114) / 31)
    $day   = (($h + $l - 7 * $m + 114) % 31) + 1
    return [DateTime]::new($y, $month, $day)
}

function Get-EventDate($ev, [int]$y) {
    $offset = 0; if ($ev.offset) { $offset = [int]$ev.offset }
    switch ($ev.rule) {
        'fixed'  { return [DateTime]::new($y, [int]$ev.month, [int]$ev.day) }
        'nth'    { return (Get-NthWeekday $y ([int]$ev.month) $ev.weekday ([int]$ev.n)).AddDays($offset) }
        'easter' { return (Get-Easter $y).AddDays($offset) }
        'advent' {
            # First Sunday of Advent = 4th Sunday before Christmas Day
            $d = [DateTime]::new($y, 12, 24)
            while ($d.DayOfWeek -ne [DayOfWeek]::Sunday) { $d = $d.AddDays(-1) }
            return $d.AddDays(-21 + $offset)
        }
        default  { throw "Unknown rule '$($ev.rule)' for $($ev.slug)" }
    }
}

function Test-NoHoliday($d) {
    # Norwegian public holidays (red days) that can fall on a weekday
    $md = $d.Month * 100 + $d.Day
    if (@(101, 501, 517, 1225, 1226) -contains $md) { return $true }
    $diff = ($d - (Get-Easter $d.Year)).Days
    return (@(-3, -2, 1, 39, 50) -contains $diff)
}

function Get-PayDate($ev, [int]$y, [int]$m) {
    # Payday: given day of month; if weekend or red day, paid the working day before
    $d = [DateTime]::new($y, $m, [math]::Min([int]$ev.day, [DateTime]::DaysInMonth($y, $m)))
    while ($d.DayOfWeek -eq [DayOfWeek]::Saturday -or $d.DayOfWeek -eq [DayOfWeek]::Sunday -or (Test-NoHoliday $d)) { $d = $d.AddDays(-1) }
    return $d
}

function Get-Occurrences($ev, [int]$count) {
    $list = @(); $y = $now.Year
    if ($ev.rule -eq 'monthly') {
        $m = $now.Month
        while ($list.Count -lt $count) {
            $d = Get-PayDate $ev $y $m
            if ($d -ge $now) { $list += $d }
            $m++; if ($m -gt 12) { $m = 1; $y++ }
        }
        return $list
    }
    while ($list.Count -lt $count) {
        $d = Get-EventDate $ev $y
        if ($d -ge $now) { $list += $d }
        $y++
    }
    return $list
}

function Get-RuleText($ev) {
    if ($ev.ruleText) { return [string]$ev.ruleText }
    $vals = @{ cname = Cap $ev.name; month = $L.months[[int]$ev.month - 1]; d = $ev.day }
    if ($ev.rule -eq 'fixed') { return T $L.rules.fixed $vals }
    $vals.ord = $L.rules.ord.([string][int]$ev.n)
    $vals.weekday = $L.days[[int][DayOfWeek]$ev.weekday]
    return T $L.rules.nth $vals
}

# ---------- page shell ----------
$adsHead = ''
if ($config.adsenseClient) {
    $adsHead = '<script async src="https://pagead2.googlesyndication.com/pagead/js/adsbygoogle.js?client=' + (Enc $config.adsenseClient) + '" crossorigin="anonymous"></script>'
}
if ($config.googleSiteVerification) {
    # Accept either just the code or the whole <meta ...> tag Google shows
    $gsv = [string]$config.googleSiteVerification
    $m = [regex]::Match($gsv, 'content="([^"]+)"'); if ($m.Success) { $gsv = $m.Groups[1].Value }
    $adsHead += "`n" + '<meta name="google-site-verification" content="' + (Enc $gsv.Trim()) + '">'
}

$shell = @'
<!DOCTYPE html>
<html lang="{{LANG}}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{{TITLE}}</title>
<meta name="description" content="{{DESC}}">
<link rel="canonical" href="{{CANON}}">
<meta property="og:title" content="{{TITLE}}">
<meta property="og:description" content="{{DESC}}">
<meta property="og:url" content="{{CANON}}">
<meta property="og:type" content="website">
<link rel="stylesheet" href="{{ROOT}}assets/style.css">
{{ADS}}
{{HEAD}}
</head>
<body>
<header class="top"><div class="wrap">
  <a class="logo" href="{{ROOT}}{{HOME}}">{{SITE}}</a>
  <nav><a href="{{ROOT}}{{HOME}}#countdowns">{{NAVC}}</a><a href="{{ROOT}}{{HOME}}#tools">{{NAVT}}</a></nav>
</div></header>
<main class="wrap">
{{BODY}}
</main>
<footer class="foot"><div class="wrap">
  <p>&copy; {{YEAR}} {{SITE}} &middot; <a href="{{ROOT}}{{ABOUT}}">{{ABOUTL}}</a> &middot; <a href="{{ROOT}}{{PRIVACY}}">{{PRIVACYL}}</a> &middot; <a href="{{ROOT}}{{ALTPATH}}">{{ALTLABEL}}</a></p>
  <p class="muted">{{UPDATED}}</p>
</div></footer>
{{SCRIPTS}}
</body>
</html>
'@

function Fill-Shell($vals) {
    $vals.SITE = Enc $site; $vals.YEAR = [string]$now.Year; $vals.LANG = $L.htmlLang
    $vals.HOME = $L.prefix; $vals.NAVC = Enc $L.ui.countdowns; $vals.NAVT = Enc $L.ui.tools
    $vals.ABOUT = "$($L.prefix)$($L.aboutSlug)/"; $vals.ABOUTL = Enc $L.ui.about
    $vals.PRIVACY = "$($L.prefix)$($L.privacySlug)/"; $vals.PRIVACYL = Enc $L.ui.privacy
    $vals.ALTPATH = $L.ui.otherLangPath; $vals.ALTLABEL = Enc $L.ui.otherLangLabel
    $vals.UPDATED = T $L.ui.updated @{ date = (FmtDate $now $L.dateLong) }
    $html = $shell
    # BODY first so tokens inside it get filled too; ROOT last
    foreach ($k in @('BODY', 'TITLE', 'DESC', 'CANON', 'ADS', 'HEAD', 'SCRIPTS', 'SITE', 'YEAR', 'LANG', 'HOME', 'NAVC', 'NAVT',
                     'ABOUTL', 'ABOUT', 'PRIVACYL', 'PRIVACY', 'ALTPATH', 'ALTLABEL', 'UPDATED', 'ROOT')) {
        $html = $html.Replace('{{' + $k + '}}', [string]$vals[$k])
    }
    return $html
}

function Write-Page([string]$path, [string]$title, [string]$desc, [string]$body, [string]$scripts = '', [string]$head = '', [double]$priority = 0.6) {
    # $path is '' for the home page or 'some/page/' for a sub page; links use {{ROOT}} + path
    $depth = ($path.ToCharArray() | Where-Object { $_ -eq '/' }).Count
    $root = '../' * $depth
    $html = Fill-Shell @{ TITLE = (Enc $title); DESC = (Enc $desc); CANON = "$base/$path"; ADS = $adsHead; HEAD = $head
                          SCRIPTS = $scripts; BODY = $body; ROOT = $root }
    $dir = Join-Path $outDir $path
    New-Item -ItemType Directory -Force $dir | Out-Null
    [IO.File]::WriteAllText((Join-Path $dir 'index.html'), $html, $utf8)
    [void]$script:pages.Add(@{ path = $path; priority = $priority })
}

function EventUrl($it) { '{{ROOT}}' + $P + $L.slugPrefix + $it.ev.slug + '/' }

function Card($it) {
    $label = if ($it.days -eq 0) { $L.ui.today } else { Days $it.days }
    '<li><a class="card" href="' + (EventUrl $it) + '"><span class="card-days">' + (Enc $label) + '</span>' +
    '<span class="card-name">' + (Enc (Cap $it.ev.name)) + '</span><span class="card-date">' + (Enc (FmtDate $it.next $L.dateShort)) + '</span></a></li>'
}

function ToolLinks($skip) {
    ($L.tools | Where-Object { $_.slug -ne $skip } | ForEach-Object {
        '<li><a class="card tool-card" href="{{ROOT}}' + $P + $_.slug + '/"><span class="card-name">' + (Enc $_.name) + '</span></a></li>' }) -join "`n"
}

# ================= build each language =================
foreach ($langFile in $languages) {
    $L = Read-JsonFile $langFile
    $P = [string]$L.prefix
    $events = Read-List $L.eventsFile

    $items = foreach ($ev in $events) {
        $occ = @(Get-Occurrences $ev 6)
        [pscustomobject]@{ ev = $ev; next = $occ[0]; occ = $occ; days = ($occ[0] - $now).Days }
    }
    $items = @($items | Sort-Object days)

    # ---------- home page ----------
    $cards = ($items | ForEach-Object { Card $_ }) -join "`n"
    $next = $items[0]
    $nextLink = '<a href="' + (EventUrl $next) + '"><strong>' + (Enc (Cap $next.ev.name)) + '</strong></a>'
    $homeBody = @"
<section class="hero">
  <h1>$($L.home.h1)</h1>
  <p class="lead">$(Enc $L.home.tagline) $(T $L.home.nextUp @{ link = $nextLink; days = (Days $next.days) })</p>
</section>
<h2 id="countdowns">$($L.home.countdownsH)</h2>
<ul class="grid">
$cards
</ul>
<h2 id="tools">$($L.home.toolsH)</h2>
<ul class="grid">
$(ToolLinks '')
</ul>
"@
    Write-Page $P (T $L.home.title @{ site = $site }) $L.home.desc $homeBody '' '' 1.0

    # ---------- countdown pages ----------
    foreach ($it in $items) {
        $ev = $it.ev; $d = $it.next; $days = $it.days; $yr = $d.Year
        # page text: language defaults, with optional per-event overrides in "tpl"
        $E = $L.event.PSObject.Copy()
        if ($ev.tpl) { foreach ($tp in $L.eventTpl.([string]$ev.tpl).PSObject.Properties) { $E | Add-Member -Force NoteProperty $tp.Name $tp.Value } }
        $weeks = [int][math]::Floor($days / 7); $rem = $days % 7
        $dates = ($it.occ | ForEach-Object { IsoDate $_ }) -join ','
        $rows = ($it.occ | ForEach-Object {
            $c1 = if ($ev.rule -eq 'monthly') { (Cap $L.months[$_.Month - 1]) + ' ' + $_.Year } else { $_.Year }
            "<tr><td>$(Enc $c1)</td><td>$(Enc (FmtDate $_ $L.dateNoYear))</td><td>$(Enc $L.days[[int]$_.DayOfWeek])</td></tr>" }) -join "`n"
        $others = ($items | Where-Object { $_.ev.slug -ne $ev.slug } | Select-Object -First 8 | ForEach-Object { Card $_ }) -join "`n"

        # $h = values for HTML text (encoded); $r = raw values for title/description
        $h = @{ name = (Enc $ev.name); cname = (Enc (Cap $ev.name)); yyyy = $yr; date = (FmtDate $d $L.dateLong); today = (FmtDate $now $L.dateLong); n = $days }
        $r = @{ name = [string]$ev.name; cname = (Cap $ev.name); yyyy = $yr; date = (FmtDate $d $L.dateLong); n = $days }

        if ($days -eq 0) {
            $lead = T $E.leadToday ($h + @{ next = (FmtDate $it.occ[1] $L.dateLong) })
            $a2 = T $E.a2today $h
        } else {
            $daysHtml = '<span class="js-days">' + $days + '</span> ' + $(if ($days -eq 1) { $L.unit.day } else { $L.unit.days })
            $lead = T $E.lead ($h + @{ days = $daysHtml })
            $a2 = T $E.a2 ($h + @{ days = (Days $days); weeks = (Pl $weeks $L.unit.week $L.unit.weeks); rem = (Days $rem); sleeps = (Pl $days $L.unit.sleep $L.unit.sleeps) })
        }

        $faq = @(
            @{ q = (T $E.q1 $r); a = (T $E.a1 $h) },
            @{ q = (T $E.q2 $r); a = $a2 },
            @{ q = (T $E.q3 $r); a = (Enc (Get-RuleText $ev)) }
        )
        $faqHtml = ($faq | ForEach-Object { "<h3>$(Enc $_.q)</h3><p>$($_.a)</p>" }) -join "`n"
        $ld = @{ '@context' = 'https://schema.org'; '@type' = 'FAQPage'
                 mainEntity = @($faq | ForEach-Object { @{ '@type' = 'Question'; name = $_.q; acceptedAnswer = @{ '@type' = 'Answer'; text = [System.Net.WebUtility]::HtmlDecode(($_.a -replace '<[^>]+>', '')) } } }) }
        $ldJson = ($ld | ConvertTo-Json -Depth 6 -Compress).Replace('</', '<\/')

        $cd = $L.cdLabels
        $body = @"
<article>
<p class="crumbs"><a href="{{ROOT}}$P">$(Enc $L.ui.home)</a> / $(Enc $L.ui.countdowns)</p>
<h1>$(T $E.h1 $h)</h1>
<div class="countdown" data-dates="$dates" data-today-text="$(Enc (T $E.todayText $r))">
  <div><b class="cd-d">$days</b><span>$($cd[0])</span></div>
  <div><b class="cd-h">0</b><span>$($cd[1])</span></div>
  <div><b class="cd-m">0</b><span>$($cd[2])</span></div>
  <div><b class="cd-s">0</b><span>$($cd[3])</span></div>
</div>
<p class="lead">$lead</p>
<p>$(Enc $ev.blurb)</p>
<h2>$(T $E.tableH $h)</h2>
<table><thead><tr><th>$($E.thYear)</th><th>$($E.thDate)</th><th>$($E.thDow)</th></tr></thead><tbody>
$rows
</tbody></table>
<h2>$($E.faqH)</h2>
$faqHtml
<h2>$($E.moreH)</h2>
<ul class="grid">
$others
</ul>
<h2>$($E.toolsH)</h2>
<ul class="grid">
$(ToolLinks '')
</ul>
</article>
"@
        $title = if ($days -eq 0) { T $E.titleToday $r } else { T $E.title $r }
        Write-Page ($P + $L.slugPrefix + $ev.slug + '/') $title (T $E.desc $r) $body '<script src="{{ROOT}}assets/countdown.js"></script>' "<script type=`"application/ld+json`">$ldJson</script>" 0.8
    }

    # ---------- tool pages ----------
    $jsStrings = ($L.js | ConvertTo-Json -Depth 4 -Compress).Replace('</', '<\/')
    $toolScripts = "<script>window.DT=$jsStrings;</script>`n" + '<script src="{{ROOT}}assets/tools.js"></script>'
    foreach ($t in $L.tools) {
        $body = @"
<article>
<p class="crumbs"><a href="{{ROOT}}$P">$(Enc $L.ui.home)</a> / $(Enc $L.ui.tools)</p>
<h1>$(Enc $t.name)</h1>
<div class="tool-box">
$($t.form)
<div class="result" aria-live="polite"></div>
</div>
$($t.text)
<h2>$($L.toolPage.otherH)</h2>
<ul class="grid">
$(ToolLinks $t.slug)
</ul>
<h2>$($L.toolPage.upcomingH)</h2>
<ul class="grid">
$(($items | Select-Object -First 6 | ForEach-Object { Card $_ }) -join "`n")
</ul>
</article>
"@
        Write-Page ($P + $t.slug + '/') (T $L.toolPage.title @{ name = $t.name; site = $site }) $t.desc $body $toolScripts '' 0.7
    }

    # ---------- about & privacy (ad networks require a privacy policy) ----------
    $pv = @{ site = (Enc $site); email = (Enc $config.contactEmail); date = (FmtDate $now $L.dateLong) }
    Write-Page ($P + $L.aboutSlug + '/') (T $L.about.title @{ site = $site }) (T $L.about.desc @{ site = $site }) ('<article>' + (T $L.about.html $pv) + '</article>') '' '' 0.3
    Write-Page ($P + $L.privacySlug + '/') (T $L.privacy.title @{ site = $site }) (T $L.privacy.desc @{ site = $site }) ('<article>' + (T $L.privacy.html $pv) + '</article>') '' '' 0.3
}

# ---------- static files ----------
Copy-Item -Recurse -Force (Join-Path $here 'assets') (Join-Path $outDir 'assets')

$L = Read-JsonFile $languages[0]
$notFound = Fill-Shell @{ TITLE = 'Page not found'; DESC = ''; CANON = "$base/"; ADS = ''; HEAD = ''; SCRIPTS = ''; ROOT = "$base/"
                         BODY = '<h1>Page not found</h1><p><a href="' + $base + '/">Go to the home page</a> &middot; <a href="' + $base + '/no/">G&aring; til forsiden</a></p>' }
[IO.File]::WriteAllText((Join-Path $outDir '404.html'), $notFound, $utf8)

$lastmod = IsoDate $now
$urls = ($script:pages | ForEach-Object { "  <url><loc>$base/$($_.path)</loc><lastmod>$lastmod</lastmod><priority>$($_.priority.ToString('0.0', $inv))</priority></url>" }) -join "`n"
[IO.File]::WriteAllText((Join-Path $outDir 'sitemap.xml'), "<?xml version=`"1.0`" encoding=`"UTF-8`"?>`n<urlset xmlns=`"http://www.sitemaps.org/schemas/sitemap/0.9`">`n$urls`n</urlset>`n", $utf8)
[IO.File]::WriteAllText((Join-Path $outDir 'robots.txt'), "User-agent: *`nAllow: /`nSitemap: $base/sitemap.xml`n", $utf8)
if ($config.adsenseClient) {
    $pub = ([string]$config.adsenseClient) -replace '^ca-', ''
    [IO.File]::WriteAllText((Join-Path $outDir 'ads.txt'), "google.com, $pub, DIRECT, f08c47fec0942fa0`n", $utf8)
}
[IO.File]::WriteAllText((Join-Path $outDir '.nojekyll'), '', $utf8)

Write-Host "Built $($script:pages.Count) pages into $Out for $(IsoDate $now)."
