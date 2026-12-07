# Checks the Hold Fire XML files: each parses, the new order copies the vanilla operateweapons
# behaviour attributes, and its sprite is the mod's own 128x128 PNG. Also checks ModConfig.xml (every Lua file
# declared) and the Mod Settings file (names, types, texts), and that each turret id with a checkbox exists in
# the installed game. Reads the installed game read-only.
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

$files = @('filelist.xml', 'Orders.xml', 'Texts/English.xml', 'ModConfig.xml', 'Config/Settings.xml')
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
Test-Check 'filelist: name' ($package.name -eq 'Hold Fire - Turret Orders') "got '$($package.name)'"
# Old name for local copies made before the rename (ContentPackage.cs:445, comma-separated; ModProject.cs:238).
Test-Check 'filelist: altnames' ($package.altnames -eq 'Hold Fire') "got '$($package.altnames)'"
# The mod version and the load line's VERSION must agree (PUBLISHING "Updating later" bumps both).
$luaVersion = [regex]::Match([IO.File]::ReadAllText((Join-Path $mod 'Lua/Autorun/holdfire.lua')), 'local VERSION = "([^"]+)"').Groups[1].Value
Test-Check 'filelist: modversion matches holdfire.lua VERSION' ($luaVersion -ne '' -and $package.modversion -eq $luaVersion) "filelist '$($package.modversion)' vs VERSION '$luaVersion'"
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
    'holdfire.weaponsfree'                   = 'Weapons free!'
    'holdfire.holdfireall'                   = 'All guns, hold fire!'
}
foreach ($key in $expectedTexts.Keys) {
    $node = $texts.SelectSingleNode($key)
    Test-Check "texts: $key" (($null -ne $node) -and ($node.InnerText -eq $expectedTexts[$key])) "got '$($node.InnerText)'"
}

# ModConfig.xml (LuaCs): with it LuaCs stops scanning Lua/Autorun, so every Lua file must be declared.
$modConfig = $docs['ModConfig.xml'].DocumentElement
Test-Check 'modconfig: root is ModConfig' ($modConfig.LocalName -eq 'ModConfig')
$luaEntries = @{}
foreach ($lua in $modConfig.SelectNodes('Lua')) {
    $luaEntries[($lua.File -replace '^%ModDir%/', '')] = $lua
}
$luaFiles = Get-ChildItem -LiteralPath (Join-Path $mod 'Lua') -Recurse -Filter '*.lua' |
    ForEach-Object { [IO.Path]::GetRelativePath($mod, $_.FullName) -replace '\\', '/' }
foreach ($file in $luaFiles) {
    Test-Check "modconfig: declares $file" $luaEntries.ContainsKey($file)
}
foreach ($file in $luaEntries.Keys) {
    Test-Check "modconfig: $file exists" (Test-Path -LiteralPath (Join-Path $mod $file))
}
$expectedLua = [ordered]@{
    # file = IsAutorun, Target, LoadPriority
    'Lua/HoldFire/holdfire_logic.lua'    = @('', '', '0')
    'Lua/HoldFire/weaponsfree_logic.lua' = @('', '', '0')
    'Lua/Autorun/holdfire.lua'           = @('true', '', '1')
    'Lua/Autorun/weaponsfree.lua'        = @('true', 'Client', '2')
}
foreach ($file in $expectedLua.Keys) {
    $entry = $luaEntries[$file]
    $want = $expectedLua[$file] -join ','
    $got = if ($null -eq $entry) { 'missing' } else { @($entry.IsAutorun, $entry.Target, $entry.LoadPriority) -join ',' }
    Test-Check "modconfig: $file IsAutorun,Target,LoadPriority" ($got -eq $want) "got '$got', want '$want'"
}
$configs = $modConfig.SelectNodes('Config')
Test-Check 'modconfig: one Config, client only' (($configs.Count -eq 1) -and
    ($configs[0].File -eq '%ModDir%/Config/Settings.xml') -and ($configs[0].Target -eq 'Client'))
Test-Check 'filelist: does not list ModConfig.xml (LuaCs reads it by path)' (
    -not ((Get-Content -Raw -LiteralPath (Join-Path $mod 'filelist.xml')) -match 'ModConfig'))

# Mod Settings file (LuaCs Configuration/Settings/Setting); texts keyed by the encoded package name.
$packageIdent = [Xml.XmlConvert]::EncodeLocalName($package.name)
Test-Check 'settings: package text prefix' ($packageIdent -eq 'Hold_x0020_Fire_x0020_-_x0020_Turret_x0020_Orders') "got '$packageIdent'"
$turretIds = @('chaingun', 'coilgun', 'doublecoilgun', 'flakcannon', 'pulselaser', 'railgun',
    'cuttinglaserturret', 'torpedolauncher', 'torpedotube', 'swarmlauncher', 'thalescannon')
$expectedSettings = [ordered]@{
    'WeaponsFreeKey' = 'control=X'
    'Chorus'         = 'bool=true'
    'SwitchBack'     = 'listString=AllGunners'
}
foreach ($id in $turretIds) { $expectedSettings["Exempt_$id"] = 'bool=false' }
$expectedSettings['ExemptOther'] = 'string='
$settingNodes = $docs['Config/Settings.xml'].SelectNodes('/Configuration/Settings/Setting')
$gotSettings = ($settingNodes | ForEach-Object { "$($_.Name):$($_.Type)=$($_.Value)" }) -join ' '
$wantSettings = ($expectedSettings.GetEnumerator() | ForEach-Object { "$($_.Key):$($_.Value)" }) -join ' '
Test-Check 'settings: names, types and defaults' ($gotSettings -eq $wantSettings) "`n  got:  $gotSettings`n  want: $wantSettings"
foreach ($setting in $settingNodes) {
    $name = $setting.Name
    $isValidName = $true
    try { [void][Xml.XmlConvert]::VerifyName($name) } catch { $isValidName = $false }
    Test-Check "settings: $name is a valid XML name" ($isValidName -and ($name -notmatch '\s'))
    foreach ($field in @('DisplayName', 'Tooltip', 'DisplayCategory')) {
        $node = $texts.SelectSingleNode("$packageIdent.$name.$field")
        Test-Check "settings: $name has $field text" (($null -ne $node) -and ($node.InnerText.Trim() -ne ''))
    }
}
# The page sorts rows by localized category, then name (LuaCsPackageSettings.cs:23-25, default string comparer):
# the key group must come above the exemptions.
function Get-Category([string]$Name) { $texts.SelectSingleNode("$packageIdent.$Name.DisplayCategory").InnerText }
$keyCategories = @('WeaponsFreeKey', 'Chorus', 'SwitchBack' | ForEach-Object { Get-Category $_ } | Sort-Object -Unique)
$exemptCategories = @(@('ExemptOther') + @($turretIds | ForEach-Object { "Exempt_$_" }) |
    ForEach-Object { Get-Category $_ } | Sort-Object -Unique)
Test-Check 'settings: one category for the key group, one for the exemptions' (
    ($keyCategories.Count -eq 1) -and ($exemptCategories.Count -eq 1)) "got '$($keyCategories -join '|')' and '$($exemptCategories -join '|')'"
$sortsFirst = ([string]::Compare($keyCategories[0], $exemptCategories[0], [StringComparison]::InvariantCulture) -lt 0) -and
    ([string]::Compare($keyCategories[0], $exemptCategories[0], [StringComparison]::Ordinal) -lt 0)
Test-Check 'settings: key group sorts above the exemptions' $sortsFirst "'$($keyCategories[0])' vs '$($exemptCategories[0])'"
$switchBack = $docs['Config/Settings.xml'].SelectSingleNode("/Configuration/Settings/Setting[@Name='SwitchBack']")
$values = @($switchBack.SelectNodes('Values/Value') | ForEach-Object { $_.Value })
Test-Check 'settings: SwitchBack values' (($values -join ',') -eq 'AllGunners,OnlySwitched') "got '$($values -join ',')'"
foreach ($value in $values) {
    Test-Check "settings: SwitchBack $value has a display name" (
        $null -ne $texts.SelectSingleNode("$packageIdent.SwitchBack.$value.DisplayName"))
}
# Every settings text uses the current package's prefix: none is left under an old package name.
$staleKeys = @($texts.ChildNodes | Where-Object { $_.NodeType -eq 'Element' -and $_.LocalName -match '_x0020_' -and
    -not $_.LocalName.StartsWith("$packageIdent.", [StringComparison]::Ordinal) } | ForEach-Object { $_.LocalName })
Test-Check 'settings: no text key under another package prefix' ($staleKeys.Count -eq 0) "got '$($staleKeys -join ', ')'"
$luaTurretIds = [regex]::Matches((Get-Content -Raw -LiteralPath (Join-Path $mod 'Lua/HoldFire/weaponsfree_logic.lua')),
    'wf\.TURRET_IDS = \{([^}]*)\}')
$luaIds = if ($luaTurretIds.Count -eq 1) {
    ([regex]::Matches($luaTurretIds[0].Groups[1].Value, '"([a-z]+)"') | ForEach-Object { $_.Groups[1].Value }) -join ','
} else { 'not found' }
Test-Check 'settings: Lua TURRET_IDS match the Exempt_ settings' ($luaIds -eq ($turretIds -join ',')) "got '$luaIds'"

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

    # Text keys the Weapons free chorus uses.
    foreach ($key in @('dialogfireturret', 'dialogaffirmative')) {
        Test-Check "vanilla chorus key: $key" ($null -ne $english.DocumentElement.SelectSingleNode($key))
    }

    # Each turret id with a checkbox is a real gun: an Item with that identifier (not nameidentifier), the
    # "turret" tag the operateweapons order targets (Order.cs:483-486), and a Turret component.
    $itemFiles = @(Get-ChildItem -LiteralPath (Join-Path $GameDir 'Content/Items') -Recurse -Filter '*.xml')
    $dlcDir = Join-Path $GameDir 'DLC'
    if (Test-Path -LiteralPath $dlcDir) {
        foreach ($dlc in Get-ChildItem -LiteralPath $dlcDir -Directory) {
            $dlcItems = Join-Path $dlc.FullName 'Content/Items'
            if (Test-Path -LiteralPath $dlcItems) {
                $itemFiles += Get-ChildItem -LiteralPath $dlcItems -Recurse -Filter '*.xml'
            }
        }
    }
    $items = @{}
    foreach ($file in $itemFiles) {
        try {
            $doc = Read-Xml $file.FullName
        } catch {
            # A file that cannot be read is reported, not skipped silently; the other files are still checked.
            $relative = [IO.Path]::GetRelativePath($GameDir, $file.FullName)
            Test-Check "game item file reads: $relative" $false $_.Exception.Message
            continue
        }
        foreach ($node in $doc.SelectNodes('//*')) {
            if ($node.LocalName -ne 'Item') { continue }
            $idAttr = $node.Attributes | Where-Object { $_.Name -eq 'identifier' } | Select-Object -First 1
            if ($null -ne $idAttr) { $items[$idAttr.Value.ToLowerInvariant()] = $node }
        }
    }
    foreach ($id in $turretIds) {
        $item = $items[$id]
        $tags = if ($null -ne $item) {
            ($item.Attributes | Where-Object { $_.Name -eq 'tags' } | Select-Object -First 1).Value
        } else { '' }
        $hasTurret = ($null -ne $item) -and (@($item.ChildNodes | Where-Object { $_.LocalName -eq 'Turret' }).Count -gt 0)
        $isTagged = ($tags -split ',' | ForEach-Object { $_.Trim().ToLowerInvariant() }) -contains 'turret'
        Test-Check "game turret: $id is an Item with the turret tag and a Turret component" (
            ($null -ne $item) -and $isTagged -and $hasTurret) "item found: $($null -ne $item), tags '$tags', Turret: $hasTurret"
    }

    # The shortcut ring insert has jobs to work on: AppropriateOrders lists naming operateweapons.
    $jobsWithGuns = @()
    $dlcJobsFiles = @()
    if (Test-Path -LiteralPath $dlcDir) {
        $dlcJobsFiles = @(Get-ChildItem -LiteralPath $dlcDir -Directory |
            ForEach-Object { Join-Path $_.FullName 'Content/Jobs.xml' } | Where-Object { Test-Path -LiteralPath $_ })
    }
    foreach ($jobsFile in @((Join-Path $GameDir 'Content/Jobs.xml')) + $dlcJobsFiles) {
        $jobsDoc = Read-Xml $jobsFile
        foreach ($job in $jobsDoc.SelectNodes('//Job')) {
            if ($null -ne $job.SelectSingleNode("AppropriateOrders/Order[@identifier='operateweapons']")) {
                $jobsWithGuns += $job.identifier
            }
        }
    }
    Test-Check 'game jobs: some suggest operateweapons in the shortcut ring' ($jobsWithGuns.Count -gt 0)
    Write-Output "info jobs with operateweapons in AppropriateOrders: $($jobsWithGuns -join ', ')"

    # The installed LuaCs package uses the same ModConfig and Config shapes.
    $luaCsDir = Join-Path $GameDir '../../workshop/content/602960/2559634234'
    if (Test-Path -LiteralPath (Join-Path $luaCsDir 'ModConfig.xml')) {
        $luaCsConfig = (Read-Xml (Join-Path $luaCsDir 'ModConfig.xml')).DocumentElement
        Test-Check 'LuaCs: ModConfig root and Lua/Config elements' (($luaCsConfig.LocalName -eq 'ModConfig') -and
            ($luaCsConfig.SelectNodes('Lua').Count -gt 0) -and ($luaCsConfig.SelectNodes('Config').Count -gt 0))
        $luaCsSettingsPath = Join-Path $luaCsDir 'Config/SettingsShared.xml'
        if (Test-Path -LiteralPath $luaCsSettingsPath) {
            $luaCsSettings = Read-Xml $luaCsSettingsPath
            Test-Check 'LuaCs: Configuration/Settings/Setting shape' (
                $luaCsSettings.SelectNodes('/Configuration/Settings/Setting').Count -gt 0)
        } else {
            Write-Output "skip LuaCs settings shape check: $luaCsSettingsPath not found"
        }
    } else {
        Write-Output "skip LuaCs shape check: $luaCsDir not found"
    }
}

Write-Output "$failures failed"
exit $(if ($failures -eq 0) { 0 } else { 1 })
