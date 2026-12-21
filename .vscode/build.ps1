param(
    [string]$Config = "Release",
    [string]$FilePath,
    [switch]$Clean,
    [switch]$RunAfterBuild,
    [switch]$SkipPriceEngine
)

function Convert-FileUriToPath {
    param([string]$FileUri)

    $uri = [Uri]$FileUri
    if (-not $uri.IsFile) {
        throw "Expected a file URI, got '$FileUri'."
    }

    $path = [Uri]::UnescapeDataString($uri.AbsolutePath)
    if ($uri.IsUnc) {
        return "\\$($uri.Host)$($path.Replace('/', '\'))"
    }
    if ($path -match '^/[A-Za-z]:/') {
        $path = $path.Substring(1)
    }
    return $path.Replace('/', '\')
}

$rootDir = $PSScriptRoot
$projectsToBuild = @(
    @{ Name = "P1"; Path = Join-Path $rootDir "..\POS\POSMain\p1.dproj"; Exe = "C:\apps\inca\bin\p1.exe" },
    @{ Name = "FSSI.PriceEngine"; Path = Join-Path $rootDir "..\POS\FSSI.PriceEngine\FSSI.PriceEngine.dproj"; Exe = "C:\apps\inca\bin\FSSI.PriceEngine.exe" }
)

$activeFile = $null
$projectPath = $null

if ($args.Count -gt 0) {
    $FilePath = (@($FilePath) + @($args)) -join ' '
}

if ($FilePath -and (Test-Path -LiteralPath $FilePath -PathType Leaf)) {
    $activeFile = Get-Item -LiteralPath $FilePath
    if ($activeFile.Extension -ieq ".dproj") {
        $projectPath = $activeFile.FullName
    } elseif ($activeFile.Extension -ieq ".dpr") {
        $matchingDproj = Join-Path $activeFile.DirectoryName ($activeFile.BaseName + ".dproj")
        if (Test-Path -LiteralPath $matchingDproj -PathType Leaf) {
            $projectPath = $matchingDproj
        }
    }
} elseif ($FilePath -like "extension-output-*") {
    $workspaceSettingsPath = Join-Path $rootDir "settings.json"
    if (-not (Test-Path -LiteralPath $workspaceSettingsPath -PathType Leaf)) {
        Write-Error "The active editor is a VS Code output tab, and workspace settings were not found at '$workspaceSettingsPath'."
        exit 1
    }

    $workspaceSettings = Get-Content -LiteralPath $workspaceSettingsPath -Raw | ConvertFrom-Json
    $settingsFileUri = $workspaceSettings.'delphiLsp.settingsFile'
    if (-not $settingsFileUri) {
        Write-Error "The active editor is a VS Code output tab. Set 'delphiLsp.settingsFile' in '$workspaceSettingsPath' to select the Delphi LSP project."
        exit 1
    }

    $settingsFilePath = Convert-FileUriToPath $settingsFileUri
    if (-not (Test-Path -LiteralPath $settingsFilePath -PathType Leaf)) {
        Write-Error "Delphi LSP settings file was not found: $settingsFilePath"
        exit 1
    }

    $lspSettings = Get-Content -LiteralPath $settingsFilePath -Raw | ConvertFrom-Json
    $projectUri = $lspSettings.settings.project
    if (-not $projectUri) {
        Write-Error "No project is configured in Delphi LSP settings file: $settingsFilePath"
        exit 1
    }

    $projectSourcePath = Convert-FileUriToPath $projectUri
    $projectPath = [System.IO.Path]::ChangeExtension($projectSourcePath, ".dproj")
    if (-not (Test-Path -LiteralPath $projectPath -PathType Leaf)) {
        Write-Error "The Delphi LSP project does not have a matching .dproj file: $projectPath"
        exit 1
    }
} elseif ($FilePath) {
    Write-Error "The active file does not exist: $FilePath. If the active editor is a VS Code output tab, the script will use the project in 'delphiLsp.settingsFile'."
    exit 1
}

if ($activeFile) {
    if (-not $projectPath) {
        $directory = $activeFile.Directory
        while ($directory) {
            $dprojFiles = @(Get-ChildItem -LiteralPath $directory.FullName -Filter "*.dproj" -File | Sort-Object Name)
            if ($dprojFiles.Count -gt 1) {
                $projectNames = ($dprojFiles | ForEach-Object { $_.Name }) -join ", "
                Write-Error "More than one Delphi project was found beside '$($activeFile.Name)': $projectNames. Open a project file or specify the intended project."
                exit 1
            }
            if ($dprojFiles.Count -eq 1) {
                $projectPath = $dprojFiles[0].FullName
                break
            }

            $dprFiles = @(Get-ChildItem -LiteralPath $directory.FullName -Filter "*.dpr" -File)
            if ($dprFiles.Count -gt 0) {
                Write-Error "Found Delphi project source '$($dprFiles[0].FullName)', but no .dproj file. MSBuild requires a .dproj project file."
                exit 1
            }

            $directory = $directory.Parent
        }
    }

    if (-not $projectPath) {
        Write-Error "No .dproj project file was found in '$($activeFile.DirectoryName)' or any parent directory."
        exit 1
    }
}

if ($projectPath) {
    $projectsToBuild = @(
        @{
            Name = [System.IO.Path]::GetFileNameWithoutExtension($projectPath)
            Path = $projectPath
        }
    )
} elseif ($SkipPriceEngine) {
    $projectsToBuild = @($projectsToBuild[0])
}

# Set up RAD Studio environment
& "C:\apps\rad\studio\23.0\bin\rsvars.bat" | Out-Null

# Ensure required BDS environment variables for Delphi MSBuild targets
if (-not $env:BDS) {
    $env:BDS = 'C:\apps\rad\studio\23.0'
}
$env:BDSBIN = Join-Path $env:BDS 'bin'
if (Test-Path $env:BDSBIN) {
    if (-not ($env:PATH -like "*${env:BDSBIN}*")) {
        $env:PATH = "$($env:BDSBIN);$env:PATH"
    }
} else {
    Write-Warning "Expected BDS bin not found at $env:BDSBIN"
}

$possibleCommon = Join-Path $env:BDS 'Common'
if (Test-Path $possibleCommon) {
    $env:BDSCOMMONDIR = $possibleCommon
}

# Probe for a working MSBuild. Prefer Visual Studio Build Tools; fall back to RAD Studio's msbuild if necessary.
$candidateMsBuilds = @(
    "C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\MSBuild\Current\Bin\MSBuild.exe",
    "C:\Program Files (x86)\Microsoft Visual Studio\2019\BuildTools\MSBuild\Current\Bin\MSBuild.exe",
    "C:\Program Files\Microsoft Visual Studio\2022\Professional\MSBuild\Current\Bin\MSBuild.exe",
    "C:\apps\rad\studio\23.0\bin\msbuild.exe",
    "msbuild"
)

$msbuild = $null
foreach ($candidate in $candidateMsBuilds) {
    try {
        if ($candidate -eq 'msbuild') {
            $cmd = Get-Command msbuild -ErrorAction SilentlyContinue
            if (-not $cmd) { continue }
            $testExe = $cmd.Path
        } else {
            if (-not (Test-Path $candidate)) { continue }
            $testExe = $candidate
        }

        # Test the executable for a usable MSBuild by asking for its version.
        & $testExe '/nologo' '/version' > $null 2>&1
        if ($LASTEXITCODE -eq 0) {
            $msbuild = $testExe
            break
        }
    } catch {
        # ignore and try next candidate
    }
}

if (-not $msbuild) {
    Write-Error "No usable MSBuild.exe found. Install Visual Studio Build Tools or update the script paths."
    exit 1
}

# Ensure MSBuild sees the Delphi BDS installation so CodeGear.Delphi.Targets is imported
$bds = $env:BDS
if (-not $bds) {
    $bds = 'C:\apps\rad\studio\23.0'
}

foreach ($projectInfo in $projectsToBuild) {
    $projectDir = Split-Path -Parent $projectInfo.Path
    Push-Location $projectDir
    try {
        Write-Host "`n=== Building $($projectInfo.Name) ==="
        Write-Host "Project: $($projectInfo.Path)"
        Write-Host "Building from: $(Get-Location)"

        $msbuildArgs = @(
            (Split-Path -Leaf $projectInfo.Path)
            $(if ($Clean) { '/t:Clean' } else { '/t:Build' })
            ("/p:Config=$Config")
            '/p:Platform=Win32'
            '/v:detailed'
            '/flp:verbosity=diagnostic;logfile=build.log'
            '/bl:build.binlog'
            "/p:BDS=$bds"
        )

        Write-Host "Using MSBuild: $msbuild"
        Write-Host "Running: $msbuild $($msbuildArgs -join ' ')"
        & $msbuild @msbuildArgs

        $exitCode = $LASTEXITCODE
        if ($exitCode -ne 0) {
            exit $exitCode
        }
    } finally {
        Pop-Location
    }
}

if ($RunAfterBuild) {
    $projectInfo = $projectsToBuild[0]
    if ($projectInfo.Exe) {
        $exePath = $projectInfo.Exe
    } else {
        $projectDir = Split-Path -Parent $projectInfo.Path
        $outputDirectory = & $msbuild $projectInfo.Path '/nologo' '/getProperty:DCC_ExeOutput' "/p:Config=$Config" '/p:Platform=Win32'
        if ($LASTEXITCODE -ne 0) {
            Write-Error "Could not determine the executable output directory for '$($projectInfo.Path)'."
            exit $LASTEXITCODE
        }

        $outputDirectory = ($outputDirectory -join [Environment]::NewLine).Trim()
        if (-not $outputDirectory) {
            Write-Error "The project did not define DCC_ExeOutput: $($projectInfo.Path)"
            exit 1
        }
        if (-not [System.IO.Path]::IsPathRooted($outputDirectory)) {
            $outputDirectory = Join-Path $projectDir $outputDirectory
        }
        $exeName = [System.IO.Path]::GetFileNameWithoutExtension($projectInfo.Path) + ".exe"
        $exePath = Join-Path $outputDirectory $exeName
    }

    Write-Host "`nBuild successful! Preparing to run $exePath..."
    if (Test-Path -LiteralPath $exePath) {
        Start-Process $exePath
    } else {
        Write-Error "The executable was not found at the configured output path: $exePath"
        exit 1
    }
}

exit 0
