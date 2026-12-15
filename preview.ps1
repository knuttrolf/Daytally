# Serves _site at http://localhost:8080 so you can look at the site on your own PC.
# Run ./build.ps1 first. Press Ctrl+C to stop.
param([int]$Port = 8080)
$root = Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) '_site'
$types = @{ '.html' = 'text/html; charset=utf-8'; '.css' = 'text/css'; '.js' = 'text/javascript'; '.xml' = 'application/xml'; '.txt' = 'text/plain' }
$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add("http://localhost:$Port/")
$listener.Start()
Write-Host "Preview running at http://localhost:$Port/"
try {
    while ($listener.IsListening) {
        $ctx = $listener.GetContext()
        $rel = [Uri]::UnescapeDataString($ctx.Request.Url.AbsolutePath).TrimStart('/')
        $file = Join-Path $root $rel
        if ((Test-Path $file -PathType Container)) { $file = Join-Path $file 'index.html' }
        $full = [IO.Path]::GetFullPath($file)
        if ($full.StartsWith([IO.Path]::GetFullPath($root)) -and (Test-Path $full -PathType Leaf)) {
            $bytes = [IO.File]::ReadAllBytes($full); $ctx.Response.StatusCode = 200
            $ext = [IO.Path]::GetExtension($full); if ($types[$ext]) { $ctx.Response.ContentType = $types[$ext] }
        } else {
            $bytes = [IO.File]::ReadAllBytes((Join-Path $root '404.html')); $ctx.Response.StatusCode = 404
            $ctx.Response.ContentType = $types['.html']
        }
        $ctx.Response.OutputStream.Write($bytes, 0, $bytes.Length)
        $ctx.Response.Close()
    }
} finally { $listener.Stop() }
