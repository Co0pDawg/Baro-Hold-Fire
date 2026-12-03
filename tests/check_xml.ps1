# Checks the Hold Fire XML files: each parses, the new order copies the vanilla operateweapons
# behaviour attributes, and its sprite is the mod's own 128x128 PNG. Reads the installed game read-only.
#   pwsh tests/check_xml.ps1 -GameDir "<Steam>/steamapps/common/Barotrauma"
# Without -GameDir (or $env:BAROTRAUMA_DIR) only the parse and key checks run.
param(
    [string]$GameDir = $env:BAROTRAUMA_DIR
)

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$mod = Join-Path $repo 'HoldFire'
$failures = 0

function Test-Check([string]$Name, [bool]$Condition, [string]$Detail = '') {
    if ($Condition) {
        Write-Output "ok   $Name"
    } else {
        Write-Output "FAIL $Name $Detail"
        $script:failures++
    }
}

function Read-Xml([string]$Path) {
    [xml](Get-Content -Raw -LiteralPath $Path)
}

$files = @('filelist.xml', 'Orders.xml', 'Texts/English.xml')
$docs = @{}
foreach ($file in $files) {
    $path = Join-Path $mod $file
    try {
        $docs[$file] = Read-Xml $path
        Test-Check "parses: $file" $true
    } catch {
        Test-Check "parses: $file" $false $_.Exception.Message
    }
}

$package = $docs['filelist.xml'].contentpackage
Test-Check 'filelist: name' ($package.name -eq 'Hold Fire')
Test-Check 'filelist: modversion' ($package.modversion -eq '0.1.0')
Test-Check 'filelist: gameversion' ($package.gameversion -eq '1.15.34.1')
Test-Check 'filelist: corepackage false' ($package.corepackage -eq 'false')
Test-Check 'filelist: lists Orders' ($package.Orders.file -eq '%ModDir%/Orders.xml')
Test-Check 'filelist: lists Text' ($package.Text.file -eq '%ModDir%/Texts/English.xml')
foreach ($entry in @($package.Orders.file, $package.Text.file)) {
    $relative = $entry -replace '^%ModDir%/', ''
    Test-Check "filelist: $relative exists" (Test-Path -LiteralPath (Join-Path $mod $relative))
}

$ordersRoot = $docs['Orders.xml'].DocumentElement
Test-Check 'orders: root is Orders' ($ordersRoot.LocalName -eq 'Orders')
Test-Check 'orders: no override or clear' (-not ($ordersRoot.SelectNodes('//override|//Override|//clear|//Clear').Count))
$order = $ordersRoot.SelectSingleNode("Order[@identifier='operateweaponsholdfire']")
Test-Check 'orders: operateweaponsholdfire defined' ($null -ne $order)
Test-Check 'orders: only one order' ($ordersRoot.SelectNodes('Order').Count -eq 1)

# The order icon is the mod's own PNG (user approved), not the vanilla atlas.
$sprites = $order.SelectNodes('Sprite')
Test-Check 'orders: one Sprite' ($sprites.Count -eq 1)
$sprite = $sprites[0]
$expectedSprite = [ordered]@{
    'name'       = 'Command_WeaponsHoldFire'
    'texture'    = '%ModDir%/holdfire_order.png'
    'sourcerect' = '0,0,128,128'
}
$spriteAttrs = ($sprite.Attributes | ForEach-Object { "$($_.Name)=$($_.Value)" }) -join ' '
$wantAttrs = ($expectedSprite.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ' '
Test-Check 'orders: sprite is the mod icon' ($spriteAttrs -eq $wantAttrs) "got '$spriteAttrs'"
$iconPath = Join-Path $mod ($sprite.texture -replace '^%ModDir%/', '')
Test-Check 'icon: file exists' (Test-Path -LiteralPath $iconPath)
if (Test-Path -LiteralPath $iconPath) {
    $bytes = [IO.File]::ReadAllBytes($iconPath)
    $signature = [byte[]](0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A)
    $isPng = ($bytes.Length -ge 24) -and (-not (Compare-Object $bytes[0..7] $signature -SyncWindow 0)) -and
        ([Text.Encoding]::ASCII.GetString($bytes, 12, 4) -eq 'IHDR')
    Test-Check 'icon: is a PNG' $isPng
    if ($isPng) {
        # IHDR width and height: big-endian 32-bit at bytes 16 and 20.
        $width = ([int]$bytes[16] -shl 24) -bor ([int]$bytes[17] -shl 16) -bor ([int]$bytes[18] -shl 8) -bor $bytes[19]
        $height = ([int]$bytes[20] -shl 24) -bor ([int]$bytes[21] -shl 16) -bor ([int]$bytes[22] -shl 8) -bor $bytes[23]
        Test-Check 'icon: 128x128' (($width -eq 128) -and ($height -eq 128)) "got ${width}x${height}"
    }
}

$texts = $docs['Texts/English.xml'].DocumentElement
Test-Check 'texts: infotexts root, English' (($texts.LocalName -eq 'infotexts') -and ($texts.language -eq 'English'))
$expectedTexts = [ordered]@{
    'ordername.operateweaponsholdfire'       = 'Operate Weapons (Hold fire)'
    'orderdialog.operateweaponsholdfire'     = '[name], man the guns and hold fire!'
    'orderdialogself.operateweaponsholdfire' = 'Manning the guns, holding fire!'
    'orderdialog.dismissed.operateweaponsholdfire' = '[name], you can stop manning the guns.'
    'holdfire.targetcallout'                 = "Target, [dir] o'clock!"
}
foreach ($key in $expectedTexts.Keys) {
    $node = $texts.SelectSingleNode($key)
    Test-Check "texts: $key" (($null -ne $node) -and ($node.InnerText -eq $expectedTexts[$key])) "got '$($node.InnerText)'"
}

if ([string]::IsNullOrWhiteSpace($GameDir)) {
    Write-Output 'skip vanilla comparison: pass -GameDir or set BAROTRAUMA_DIR'
} else {
    $vanillaOrders = Read-Xml (Join-Path $GameDir 'Content/Orders.xml')
    $vanilla = $vanillaOrders.DocumentElement.SelectSingleNode("Order[@identifier='operateweapons']")
    Test-Check 'vanilla: operateweapons found' ($null -ne $vanilla)
    $ignored = @('name', 'identifier')
    $vanillaAttrs = @{}
    foreach ($a in $vanilla.Attributes) { if ($ignored -notcontains $a.Name) { $vanillaAttrs[$a.Name] = $a.Value } }
    $modAttrs = @{}
    foreach ($a in $order.Attributes) { if ($ignored -notcontains $a.Name) { $modAttrs[$a.Name] = $a.Value } }
    $vanillaList = ($vanillaAttrs.GetEnumerator() | Sort-Object Name | ForEach-Object { "$($_.Name)=$($_.Value)" }) -join ' '
    $modList = ($modAttrs.GetEnumerator() | Sort-Object Name | ForEach-Object { "$($_.Name)=$($_.Value)" }) -join ' '
    Test-Check 'order attributes equal vanilla operateweapons (minus name, identifier)' ($vanillaList -eq $modList) "`n  vanilla: $vanillaList`n  mod:     $modList"

    # Vanilla's option-less key pattern, which the mod's keys follow. The dismissal key is
    # OrderDialog.dismissed.<order identifier> (Order.cs:304-318 with the option from Order.cs:434-441).
    $english = Read-Xml (Join-Path $GameDir 'Content/Texts/English/EnglishVanilla.xml')
    foreach ($key in @('ordername.operateweapons', 'orderdialog.operateweapons', 'orderdialogself.operateweapons',
            'orderdialog.dismissed.operateweapons')) {
        Test-Check "vanilla key pattern: $key" ($null -ne $english.DocumentElement.SelectSingleNode($key))
    }
    Test-Check 'vanilla infotexts root matches' (($english.DocumentElement.LocalName -eq $texts.LocalName) -and
        ($english.DocumentElement.language -eq $texts.language) -and
        ($english.DocumentElement.nowhitespace -eq $texts.nowhitespace) -and
        ($english.DocumentElement.translatedname -eq $texts.translatedname))
}

Write-Output "$failures failed"
exit $(if ($failures -eq 0) { 0 } else { 1 })
