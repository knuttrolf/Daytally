# Builds the whole static site into ./_site
# Usage:  ./build.ps1                 (uses today's date, UTC)
#         ./build.ps1 -Today 2027-07-01   (pretend it is another day, for testing)
param([string]$Today = '', [string]$Out = '_site')
$ErrorActionPreference = 'Stop'

$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$inv  = [Globalization.CultureInfo]::InvariantCulture
$utf8 = New-Object System.Text.UTF8Encoding($false)

function Read-JsonFile($name) { [IO.File]::ReadAllText((Join-Path $here $name), $utf8) | ConvertFrom-Json }
function Enc($s) { [System.Net.WebUtility]::HtmlEncode([string]$s) }
function Cap($s) { $s = [string]$s; if ($s.Length -eq 0) { return $s }; $s.Substring(0,1).ToUpper() + $s.Substring(1) }
function LongDate($d) { $d.ToString('dddd, MMMM d, yyyy', $inv) }
function IsoDate($d)  { $d.ToString('yyyy-MM-dd', $inv) }
function Plural($n, $word) { if ($n -eq 1) { "$n $word" } else { "$n ${word}s" } }

$config = Read-JsonFile 'site.config.json'
# (Windows PowerShell 5.1 returns a JSON array as one object, so unroll it explicitly)
$events = New-Object System.Collections.ArrayList
foreach ($e in (Read-JsonFile 'events.json')) { foreach ($x in $e) { [void]$events.Add($x) } }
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
        default  { throw "Unknown rule '$($ev.rule)' for $($ev.slug)" }
    }
}

function Get-Occurrences($ev, [int]$count) {
    $list = @(); $y = $now.Year
    while ($list.Count -lt $count) {
        $d = Get-EventDate $ev $y
        if ($d -ge $now) { $list += $d }
        $y++
    }
    return $list
}

function Get-RuleText($ev) {
    if ($ev.ruleText) { return [string]$ev.ruleText }
    $name = Cap $ev.name
    $monthName = [DateTime]::new(2000, [int]$ev.month, 1).ToString('MMMM', $inv)
    if ($ev.rule -eq 'fixed') {
        return "$name is on $monthName $($ev.day) every year, so the date stays the same but the day of the week changes."
    }
    $ord = @{ 1 = 'first'; 2 = 'second'; 3 = 'third'; 4 = 'fourth'; -1 = 'last' }[[int]$ev.n]
    return "$name falls on the $ord $($ev.weekday) of $monthName, so the date changes from year to year."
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
<html lang="en">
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
  <a class="logo" href="{{ROOT}}">{{SITE}}</a>
  <nav><a href="{{ROOT}}#countdowns">Countdowns</a><a href="{{ROOT}}#tools">Date tools</a></nav>
</div></header>
<main class="wrap">
{{BODY}}
</main>
<footer class="foot"><div class="wrap">
  <p>&copy; {{YEAR}} {{SITE}} &middot; <a href="{{ROOT}}about/">About</a> &middot; <a href="{{ROOT}}privacy/">Privacy</a></p>
  <p class="muted">Page updated {{UPDATED}}. Countdowns run live in your browser using your local time.</p>
</div></footer>
{{SCRIPTS}}
</body>
</html>
'@

function Fill-Shell($vals) {
    $vals.SITE = Enc $site; $vals.YEAR = [string]$now.Year; $vals.UPDATED = LongDate $now
    $html = $shell
    # BODY first so any {{ROOT}} inside it is filled too; ROOT last
    foreach ($k in @('BODY', 'TITLE', 'DESC', 'CANON', 'ADS', 'HEAD', 'SCRIPTS', 'SITE', 'YEAR', 'UPDATED', 'ROOT')) {
        $html = $html.Replace('{{' + $k + '}}', [string]$vals[$k])
    }
    return $html
}

function Write-Page([string]$path, [string]$title, [string]$desc, [string]$body, [string]$scripts = '', [string]$head = '', [double]$priority = 0.6) {
    # $path is '' for the home page or 'some-page/' for a sub page
    $root = ''; if ($path) { $root = '../' }
    $html = Fill-Shell @{ TITLE = (Enc $title); DESC = (Enc $desc); CANON = "$base/$path"; ADS = $adsHead; HEAD = $head
                          SCRIPTS = $scripts; BODY = $body; ROOT = $root }
    $dir = Join-Path $outDir $path
    New-Item -ItemType Directory -Force $dir | Out-Null
    [IO.File]::WriteAllText((Join-Path $dir 'index.html'), $html, $utf8)
    [void]$script:pages.Add(@{ path = $path; priority = $priority })
}

# ---------- work out upcoming dates ----------
$items = foreach ($ev in $events) {
    $occ = @(Get-Occurrences $ev 6)
    [pscustomobject]@{ ev = $ev; next = $occ[0]; occ = $occ; days = ($occ[0] - $now).Days }
}
$items = @($items | Sort-Object days)

function Card($it, $root) {
    $label = if ($it.days -eq 0) { 'Today!' } elseif ($it.days -eq 1) { '1 day' } else { "$($it.days) days" }
    '<li><a class="card" href="' + $root + 'days-until-' + $it.ev.slug + '/"><span class="card-days">' + $label + '</span>' +
    '<span class="card-name">' + (Enc (Cap $it.ev.name)) + '</span><span class="card-date">' + $it.next.ToString('MMM d, yyyy', $inv) + '</span></a></li>'
}

# ---------- tool definitions ----------
$tools = @(
    @{ slug = 'days-between-dates'; name = 'Days Between Dates Calculator'; short = 'Days between dates'
       desc = 'Count the exact number of days, weeks, months and years between any two dates. Free and instant.'
       form = @'
<form data-tool="between" class="tool">
  <label>Start date <input type="date" name="a" data-today required></label>
  <label>End date <input type="date" name="b" required></label>
  <label class="check"><input type="checkbox" name="inc"> Include the end date (add 1 day)</label>
</form>
'@
       text = '<p>Enter two dates to see how many days separate them. The calculator also breaks the gap down into weeks and into years, months and days, which is handy for project deadlines, pregnancy and due-date planning, notice periods and anniversaries.</p><p>By default the start date is counted and the end date is not, which matches how most people count durations (for example, Monday to Friday is 4 days). Tick <em>Include the end date</em> if you need both days counted.</p>' },
    @{ slug = 'age-calculator'; name = 'Age Calculator'; short = 'Age calculator'
       desc = 'Find your exact age in years, months and days, plus total days lived and a countdown to your next birthday.'
       form = @'
<form data-tool="age" class="tool">
  <label>Date of birth <input type="date" name="dob" required></label>
  <label>Age on this date <input type="date" name="on" data-today required></label>
</form>
'@
       text = '<p>Enter a date of birth to get an exact age in years, months and days, along with the total number of weeks and days lived and how long it is until the next birthday.</p><p>Change the second date to find out how old someone was, or will be, on any day, such as a wedding, graduation or retirement date.</p>' },
    @{ slug = 'add-days-to-date'; name = 'Add or Subtract Days from a Date'; short = 'Add days to a date'
       desc = 'Add or subtract days, weeks, months or years from any date to find the resulting date and weekday.'
       form = @'
<form data-tool="add" class="tool">
  <label>Start date <input type="date" name="a" data-today required></label>
  <div class="row">
    <label>Operation <select name="op"><option value="1">Add</option><option value="-1">Subtract</option></select></label>
    <label>Amount <input type="number" name="n" value="30" min="0" step="1" required></label>
    <label>Unit <select name="unit"><option value="d">Days</option><option value="w">Weeks</option><option value="m">Months</option><option value="y">Years</option></select></label>
  </div>
</form>
'@
       text = '<p>Need to know the date 90 days from today, or 6 weeks ago? Pick a start date, choose add or subtract, and the result appears instantly with its day of the week.</p><p>When adding months, dates that do not exist (such as February 30) are moved to the last day of that month.</p>' },
    @{ slug = 'business-days-calculator'; name = 'Business Days Calculator'; short = 'Business days'
       desc = 'Count working days (Monday to Friday) between two dates, excluding weekends.'
       form = @'
<form data-tool="business" class="tool">
  <label>Start date <input type="date" name="a" data-today required></label>
  <label>End date <input type="date" name="b" required></label>
</form>
'@
       text = '<p>Count the number of weekdays between two dates, counting both the start and end dates. Weekends (Saturday and Sunday) are excluded.</p><p>Public holidays are not removed automatically, so subtract any holidays that fall in your range. See the countdown pages for upcoming holiday dates.</p>' }
)

function ToolLinks($root, $skip) {
    ($tools | Where-Object { $_.slug -ne $skip } | ForEach-Object { '<li><a class="card tool-card" href="' + $root + $_.slug + '/"><span class="card-name">' + (Enc $_.name) + '</span></a></li>' }) -join "`n"
}

# ---------- home page ----------
$cards = ($items | ForEach-Object { Card $_ '' }) -join "`n"
$next = $items[0]
$homeBody = @"
<section class="hero">
  <h1>How many days until&hellip;?</h1>
  <p class="lead">$(Enc $config.tagline) Next up: <a href="days-until-$($next.ev.slug)/"><strong>$(Enc (Cap $next.ev.name))</strong></a> in <strong>$(Plural $next.days 'day')</strong>.</p>
</section>
<h2 id="countdowns">Upcoming holidays &amp; events</h2>
<ul class="grid">
$cards
</ul>
<h2 id="tools">Free date calculators</h2>
<ul class="grid">
$(ToolLinks '' '')
</ul>
"@
Write-Page '' "$site - How Many Days Until? Holiday Countdowns & Date Calculators" "Live countdowns showing how many days until Christmas, Halloween, Easter, Thanksgiving and every major holiday, plus free date calculators." $homeBody '' '' 1.0

# ---------- countdown pages ----------
foreach ($it in $items) {
    $ev = $it.ev; $name = Cap $ev.name; $nameMid = [string]$ev.name
    $d = $it.next; $days = $it.days; $yr = $d.Year
    $weeks = [int][math]::Floor($days / 7); $rem = $days % 7
    $dates = ($it.occ | ForEach-Object { IsoDate $_ }) -join ','
    $rows = ($it.occ | ForEach-Object { "<tr><td>$($_.Year)</td><td>$($_.ToString('MMMM d', $inv))</td><td>$($_.ToString('dddd', $inv))</td></tr>" }) -join "`n"
    $others = ($items | Where-Object { $_.ev.slug -ne $ev.slug } | Select-Object -First 8 | ForEach-Object { Card $_ '../' }) -join "`n"

    if ($days -eq 0) {
        $lead = "Today, $(LongDate $d), is $(Enc $nameMid)! The next one after this is on $(LongDate $it.occ[1])."
        $faqDays = "It is $(Enc $nameMid) today."
    } else {
        $lead = "As of $(LongDate $now), there are <strong><span class=`"js-days`">$days</span> days</strong> until $(Enc $nameMid) $yr, which falls on <strong>$(LongDate $d)</strong>."
        $faqDays = "There are $(Plural $days 'day') until $(Enc $nameMid), or $(Plural $weeks 'week') and $(Plural $rem 'day'). That is $(Plural $days 'sleep') for anyone counting down with kids!"
    }

    $faq = @(
        @{ q = "What day is $name $yr?"; a = "$name $yr falls on $(LongDate $d)." },
        @{ q = "How many days until $($nameMid)?"; a = $faqDays },
        @{ q = "How is the date of $nameMid decided?"; a = (Get-RuleText $ev) }
    )
    $faqHtml = ($faq | ForEach-Object { "<h3>$(Enc $_.q)</h3><p>$($_.a)</p>" }) -join "`n"
    $ld = @{ '@context' = 'https://schema.org'; '@type' = 'FAQPage'
             mainEntity = @($faq | ForEach-Object { @{ '@type' = 'Question'; name = $_.q; acceptedAnswer = @{ '@type' = 'Answer'; text = [System.Net.WebUtility]::HtmlDecode(($_.a -replace '<[^>]+>', '')) } } }) }
    $ldJson = ($ld | ConvertTo-Json -Depth 6 -Compress).Replace('</', '<\/')

    $body = @"
<article>
<p class="crumbs"><a href="../">Home</a> / Countdowns</p>
<h1>How many days until $(Enc $nameMid)?</h1>
<div class="countdown" data-dates="$dates" data-name="$(Enc $nameMid)">
  <div><b class="cd-d">$days</b><span>days</span></div>
  <div><b class="cd-h">0</b><span>hours</span></div>
  <div><b class="cd-m">0</b><span>minutes</span></div>
  <div><b class="cd-s">0</b><span>seconds</span></div>
</div>
<p class="lead">$lead</p>
<p>$(Enc $ev.blurb)</p>
<h2>$name dates for the next few years</h2>
<table><thead><tr><th>Year</th><th>Date</th><th>Day of the week</th></tr></thead><tbody>
$rows
</tbody></table>
<h2>Frequently asked questions</h2>
$faqHtml
<h2>More countdowns</h2>
<ul class="grid">
$others
</ul>
<h2>Date calculators</h2>
<ul class="grid">
$(ToolLinks '../' '')
</ul>
</article>
"@
    $title = if ($days -eq 0) { "It's $name Today! Next $name Countdown" } else { "How Many Days Until $name $yr? ($days Days) - Live Countdown" }
    $desc  = "Live countdown to $nameMid $yr. There are $days days until $nameMid ($(LongDate $d)). See the date for the next 5 years."
    Write-Page "days-until-$($ev.slug)/" $title $desc $body '<script src="../assets/countdown.js"></script>' "<script type=`"application/ld+json`">$ldJson</script>" 0.8
}

# ---------- tool pages ----------
foreach ($t in $tools) {
    $body = @"
<article>
<p class="crumbs"><a href="../">Home</a> / Date tools</p>
<h1>$(Enc $t.name)</h1>
<div class="tool-box">
$($t.form)
<div class="result" aria-live="polite"></div>
</div>
$($t.text)
<h2>Other date tools</h2>
<ul class="grid">
$(ToolLinks '../' $t.slug)
</ul>
<h2>Upcoming countdowns</h2>
<ul class="grid">
$(($items | Select-Object -First 6 | ForEach-Object { Card $_ '../' }) -join "`n")
</ul>
</article>
"@
    Write-Page "$($t.slug)/" "$($t.name) - Free & Instant | $site" $t.desc $body '<script src="../assets/tools.js"></script>' '' 0.7
}

# ---------- about & privacy (ad networks require a privacy policy) ----------
$contact = Enc $config.contactEmail
Write-Page 'about/' "About $site" "About $site, a free site with holiday countdowns and date calculators." @"
<article><h1>About $(Enc $site)</h1>
<p>$(Enc $site) is a free website that answers one simple question: <em>how long until&hellip;?</em> Every countdown runs live in your browser, and the pages are refreshed automatically every day.</p>
<p>We also offer free date calculators for counting days between dates, working out ages, adding days to a date and counting business days.</p>
<p>Questions or suggestions? Email <a href="mailto:$contact">$contact</a>.</p></article>
"@ '' '' 0.3

Write-Page 'privacy/' "Privacy Policy - $site" "Privacy policy for $site." @"
<article><h1>Privacy Policy</h1>
<p>Last updated: $(LongDate $now)</p>
<p>$(Enc $site) does not ask you to create an account and does not collect personal information through its calculators. All calculations happen in your browser and are not sent to us.</p>
<h2>Advertising and cookies</h2>
<p>This site may show ads served by third parties such as Google. These vendors may use cookies to serve ads based on your previous visits to this and other websites. Google's use of advertising cookies enables it and its partners to serve ads based on your visits to this site and/or other sites on the internet. You can opt out of personalized advertising by visiting <a href="https://www.google.com/settings/ads" rel="nofollow">Google Ads Settings</a> or <a href="https://www.aboutads.info" rel="nofollow">www.aboutads.info</a>.</p>
<h2>Hosting</h2>
<p>This site is hosted on GitHub Pages, which may log basic technical information such as IP addresses for security purposes.</p>
<h2>Contact</h2>
<p>Questions about this policy can be sent to <a href="mailto:$contact">$contact</a>.</p></article>
"@ '' '' 0.3

# ---------- static files ----------
Copy-Item -Recurse -Force (Join-Path $here 'assets') (Join-Path $outDir 'assets')

$notFound = Fill-Shell @{ TITLE = 'Page not found'; DESC = ''; CANON = "$base/"; ADS = ''; HEAD = ''; SCRIPTS = ''; ROOT = "$base/"
                         BODY = '<h1>Page not found</h1><p><a href="' + $base + '/">Go to the home page</a></p>' }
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
