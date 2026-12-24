# Fuseo for Windows の配布物を作る（docs/windows-design.md §6）。Windows（VM）で実行する:
#   powershell -NoProfile -ExecutionPolicy Bypass -File scripts\publish.ps1 [-Rids win-x64,win-arm64] [-Sign]
# 成果物（publish\ の下）:
#   Fuseo-win-<ver>-x64.zip / -arm64.zip  … 中身は Fuseo.exe・README.txt・LICENSE.txt・THIRD-PARTY-NOTICES.txt の 4 つだけ
#   SHA256SUMS.txt                         … zip と exe の SHA-256（LP・窓の杜に載せる値）
# exe は自己完結・単一ファイル。pdfium.dll と WPF のネイティブ DLL も exe の中に入れる（起動時に一時フォルダへ展開される）。
# -Sign で Fuseo.exe に ATI の電子署名を付ける（Azure Artifact Signing。2026-11-15 方針変更: 無署名だと
# スマート アプリ コントロールで起動できないため）。認証は、署名する Windows で竹屋さんが az login した状態を使う
# （秘密は置かない）。設定は scripts\windows-signing-metadata.json。部品の場所は FUSEO_SIGNTOOL / FUSEO_SIGN_DLIB で変えられる。
# 署名は zip と SHA256SUMS を作る前に行う（ハッシュは署名後の exe の値）。通信する部品は入れない。
param(
    [string[]]$Rids = @('win-x64', 'win-arm64'),
    # E2E 用の exe（試験用の口 FUSEO_DATA_DIR が効く）を作る。出力は publish-testing\ の *-TESTING。配布には使わない
    [switch]$Testing,
    # 配布用の exe に ATI の電子署名を付ける（公開する版は必ず付ける）
    [switch]$Sign
)
$ErrorActionPreference = 'Stop'
if ($Sign -and $Testing) { throw 'E2E 用の exe には署名しない（-Sign と -Testing は同時に使えない）' }
$root = Split-Path -Parent $PSScriptRoot          # windows\
$repo = Split-Path -Parent $root                  # リポジトリ直下（LICENSE）
$version = ([xml](Get-Content -Raw "$root\Directory.Build.props")).Project.PropertyGroup.Version
if (-not $version) { throw 'Directory.Build.props に Version が無い' }
$out = Join-Path $root ($(if ($Testing) { 'publish-testing' } else { 'publish' }))
$testingProp = if ($Testing) { '-p:FuseoTesting=true' } else { '-p:FuseoTesting=false' }
if (Test-Path $out) { Remove-Item -Recurse -Force $out }
New-Item -ItemType Directory -Force $out | Out-Null

function WriteText($path, $text) {
    $crlf = ($text -replace "`r`n", "`n") -replace "`n", "`r`n"
    [System.IO.File]::WriteAllText($path, $crlf, (New-Object System.Text.UTF8Encoding $true))
}

function SignExe($path) {
    $signtool = if ($env:FUSEO_SIGNTOOL) { $env:FUSEO_SIGNTOOL } else { 'C:\Program Files (x86)\Windows Kits\10\bin\10.0.26100.0\x64\signtool.exe' }
    $dlib = if ($env:FUSEO_SIGN_DLIB) { $env:FUSEO_SIGN_DLIB } else { 'C:\dev\signing\client\bin\x64\Azure.CodeSigning.Dlib.dll' }
    $meta = Join-Path $PSScriptRoot 'windows-signing-metadata.json'
    foreach ($f in @($signtool, $dlib, $meta)) { if (-not (Test-Path $f)) { throw "署名の部品が見つからない: $f" } }
    # 部品は .NET 10（x64）が要る。足りないと signtool が何も出さずに終了コード 3 で落ちる
    & $signtool sign /fd SHA256 /tr http://timestamp.acs.microsoft.com /td SHA256 /dlib $dlib /dmdf $meta $path
    if ($LASTEXITCODE -ne 0) { throw "署名に失敗（signtool 終了コード $LASTEXITCODE。az login 済みか、x64 の .NET 10 が入っているか）: $path" }
    $sig = Get-AuthenticodeSignature $path
    if ($sig.Status -ne 'Valid') { throw "署名が有効でない（$($sig.Status)）: $path" }
    if ($sig.SignerCertificate.Subject -notlike '*CN=ATI株式会社*') { throw "署名者が ATI株式会社 でない: $($sig.SignerCertificate.Subject)" }
    if (-not $sig.TimeStamperCertificate) { throw "タイムスタンプが付いていない: $path" }
    Write-Host "    署名: Valid（$($sig.SignerCertificate.Subject.Split(',')[0])・タイムスタンプあり）"
}

$sums = New-Object System.Collections.Generic.List[string]
foreach ($rid in $Rids) {
    $arch = $rid -replace '^win-', ''
    $bin = Join-Path $out "bin-$arch"
    Write-Host "==> publish $rid ($version)"
    # 配布用と E2E 用（FuseoTesting）を切り替えても、MSBuild の差分ビルドは定義の違いでは作り直さない。
    # 前の版の Fuseo.dll が混ざらないよう、アプリの中間・出力を毎回消してから作る（点検は下で行う）。
    Remove-Item -Recurse -Force "$root\src\Fuseo.App\obj\Release", "$root\src\Fuseo.App\bin\Release" -ErrorAction SilentlyContinue
    dotnet publish "$root\src\Fuseo.App\Fuseo.App.csproj" -c Release -r $rid --self-contained true `
        -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true -p:EnableCompressionInSingleFile=true `
        -p:DebugType=None -p:DebugSymbols=false -p:GenerateDocumentationFile=false $testingProp -o $bin -nologo -v q
    if ($LASTEXITCODE -ne 0) { throw "dotnet publish に失敗: $rid" }

    # 配布用の exe に試験用の口が入っていないこと（exe は圧縮されて文字列が見えないので、元の Fuseo.dll を調べる）
    # obj には中身のない参照用の Fuseo.dll（ref\・refint\）もできる。それを調べると必ず「口なし」になるので、本体を 1 つに決めて調べる
    $dlls = @(Get-ChildItem "$root\src\Fuseo.App\obj\Release" -Recurse -Filter Fuseo.dll | Where-Object { $_.Directory.Name -eq $rid })
    if ($dlls.Count -ne 1) { throw "点検用の Fuseo.dll が 1 つに決まらない（$($dlls.Count) 個）: $rid" }
    $dll = $dlls[0]
    $bytes = [System.IO.File]::ReadAllBytes($dll.FullName)
    # dll の中の文字列（UTF-16）は奇数バイト目から始まることもある。ずらした両方で探さないと見逃す
    $utf16 = [System.Text.Encoding]::Unicode
    $hasHook = $utf16.GetString($bytes).Contains('FUSEO_DATA_DIR') -or $utf16.GetString($bytes, 1, $bytes.Length - 1).Contains('FUSEO_DATA_DIR')
    if ($Testing -and -not $hasHook) { throw "E2E 用なのに FUSEO_DATA_DIR が入っていない: $rid" }
    if (-not $Testing -and $hasHook) { throw "配布用の exe に試験用の口（FUSEO_DATA_DIR）が入っている: $rid" }
    Write-Host "    試験用の口: $(if ($hasHook) { 'あり（E2E 用）' } else { 'なし（配布用）' })"

    # exe 1 つだけのはず（pdfium.dll などが横に出ていたら単一ファイル化の失敗）
    $emitted = @(Get-ChildItem $bin -File -Recurse)
    if ($emitted.Count -ne 1 -or $emitted[0].Name -ne 'Fuseo.exe') {
        throw "exe 以外が出力された: $(($emitted | ForEach-Object { $_.Name }) -join ', ')"
    }

    $name = "Fuseo-win-$version-$arch" + $(if ($Testing) { '-TESTING' } else { '' })
    $stage = Join-Path $out $name
    New-Item -ItemType Directory -Force $stage | Out-Null
    Copy-Item "$bin\Fuseo.exe" $stage
    if ($Sign) { SignExe "$stage\Fuseo.exe" } elseif (-not $Testing) { Write-Host '    署名: なし（公開する版は -Sign を付ける）' }
    # テキストは UTF-8（BOM 付き）・CRLF にそろえる（古いメモ帳でも文字化けしないように）
    WriteText "$stage\README.txt" ((Get-Content -Raw -Encoding UTF8 "$root\packaging\README.txt") -replace '\{VERSION\}', $version)
    WriteText "$stage\LICENSE.txt" (Get-Content -Raw -Encoding UTF8 "$repo\LICENSE")
    WriteText "$stage\THIRD-PARTY-NOTICES.txt" (Get-Content -Raw -Encoding UTF8 "$root\THIRD-PARTY-NOTICES.txt")
    $expected = @('Fuseo.exe', 'LICENSE.txt', 'README.txt', 'THIRD-PARTY-NOTICES.txt')
    $actual = @(Get-ChildItem $stage -File | ForEach-Object { $_.Name } | Sort-Object)
    if (($actual -join '|') -ne ($expected -join '|')) { throw "zip の中身が想定と違う: $($actual -join ', ')" }

    $zip = Join-Path $out "$name.zip"
    Compress-Archive -Path "$stage\*" -DestinationPath $zip -CompressionLevel Optimal
    foreach ($f in @($zip, "$stage\Fuseo.exe")) {
        $h = (Get-FileHash -Algorithm SHA256 $f).Hash.ToLowerInvariant()
        $rel = if ($f -eq $zip) { "$name.zip" } else { "$name/Fuseo.exe" }
        $sums.Add("$h  $rel")
    }
    $mb = [math]::Round((Get-Item $zip).Length / 1MB, 1)
    $exeMb = [math]::Round((Get-Item "$stage\Fuseo.exe").Length / 1MB, 1)
    Write-Host "    $name.zip  $mb MB（exe $exeMb MB）"
}
# 改行は CRLF・BOM なし（Windows の certutil / Get-FileHash の値と見比べやすく）
[System.IO.File]::WriteAllText((Join-Path $out 'SHA256SUMS.txt'), (($sums -join "`r`n") + "`r`n"), (New-Object System.Text.UTF8Encoding $false))
Get-Content (Join-Path $out 'SHA256SUMS.txt')
