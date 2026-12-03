# Checks the Hold Fire XML files: each parses, and the new order copies the vanilla operateweapons
# behaviour attributes and sprite. Reads the installed game read-only.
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

$texts = $docs['Texts/English.xml'].DocumentElement
Test-Check 'texts: infotexts root, English' (($texts.LocalName -eq 'infotexts') -and ($texts.language -eq 'English'))
$expectedTexts = [ordered]@{
    'ordername.operateweaponsholdfire'       = 'Operate Weapons (Hold fire)'
    'orderdialog.operateweaponsholdfire'     = '[name], man the guns and hold fire!'
    'orderdialogself.operateweaponsholdfire' = 'Manning the guns, holding fire!'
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
    Test-Check 'sprite equals vanilla' ($vanilla.Sprite.OuterXml -eq $order.Sprite.OuterXml) "vanilla $($vanilla.Sprite.OuterXml) mod $($order.Sprite.OuterXml)"
    Test-Check 'vanilla sprite texture exists' (Test-Path -LiteralPath (Join-Path $GameDir $order.Sprite.texture))

    # Vanilla's option-less key pattern, which the mod's keys follow.
    $english = Read-Xml (Join-Path $GameDir 'Content/Texts/English/EnglishVanilla.xml')
    foreach ($key in @('ordername.operateweapons', 'orderdialog.operateweapons', 'orderdialogself.operateweapons')) {
        Test-Check "vanilla key pattern: $key" ($null -ne $english.DocumentElement.SelectSingleNode($key))
    }
    Test-Check 'vanilla infotexts root matches' (($english.DocumentElement.LocalName -eq $texts.LocalName) -and
        ($english.DocumentElement.language -eq $texts.language) -and
        ($english.DocumentElement.nowhitespace -eq $texts.nowhitespace) -and
        ($english.DocumentElement.translatedname -eq $texts.translatedname))
}

Write-Output "$failures failed"
exit $(if ($failures -eq 0) { 0 } else { 1 })
