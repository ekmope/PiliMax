param(
    [string]$platform = ""
)

# Derive the application root from this script, independent of the caller's cwd.
$Workspace = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot "../..") -ErrorAction Stop).Path
if (-not (Test-Path -LiteralPath (Join-Path $Workspace 'pubspec.yaml') -PathType Leaf) -or
    -not (Test-Path -LiteralPath (Join-Path $Workspace 'lib/main.dart') -PathType Leaf)) {
    throw 'Unable to identify the application workspace.'
}
if ([string]::IsNullOrWhiteSpace($env:FLUTTER_ROOT)) {
    throw 'FLUTTER_ROOT must point to a Flutter SDK checkout.'
}
$FlutterRoot = (Resolve-Path -LiteralPath $env:FLUTTER_ROOT -ErrorAction Stop).Path
$flutterCommand = if ($env:OS -eq 'Windows_NT') { 'bin/flutter.bat' } else { 'bin/flutter' }
$FlutterExecutable = Join-Path $FlutterRoot $flutterCommand
if ($FlutterRoot -eq $Workspace -or
    -not (Test-Path -LiteralPath $FlutterExecutable -PathType Leaf) -or
    -not (Test-Path -LiteralPath (Join-Path $FlutterRoot 'packages/flutter/lib/widgets.dart') -PathType Leaf)) {
    throw 'FLUTTER_ROOT is not a separate Flutter SDK.'
}
foreach ($root in @($Workspace, $FlutterRoot)) {
    $top = & git -C $root rev-parse --show-toplevel
    if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($top) -or
        (Resolve-Path -LiteralPath $top -ErrorAction Stop).Path -ne $root) {
        throw "Expected an independent Git checkout at $root"
    }
}

# Check the complete ordered patch set, including files touched more than once.
# Never roll back edits in either checkout. A partial or conflicting set stops here.
function Invoke-CheckedPatchSet {
    param(
        [Parameter(Mandatory = $true)][string]$Root,
        [Parameter(Mandatory = $true)][string[]]$Patches,
        [switch]$RequireClean
    )
    $paths = foreach ($patch in $Patches) {
        (Resolve-Path -LiteralPath (Join-Path $Workspace $patch) -ErrorAction Stop).Path
    }
    $reversePaths = @($paths)
    [array]::Reverse($reversePaths)
    & git -C $Root apply --reverse --check -- @reversePaths *> $null
    if ($LASTEXITCODE -eq 0) {
        Write-Host "Patch set already applied at $Root"
        return
    }
    if ($RequireClean) {
        $dirty = & git --no-optional-locks -C $Root status --porcelain --untracked-files=no
        if ($LASTEXITCODE -ne 0 -or $dirty) {
            throw "SDK has tracked changes or is unavailable. Use a clean SDK checkout at $Root."
        }
    }
    & git -C $Root apply --check -- @paths
    if ($LASTEXITCODE -ne 0) {
        throw "Patch set is incompatible with $Root. No patches were applied there."
    }
    & git -C $Root apply -- @paths
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to apply patch set at $Root"
    }
    Write-Host "Applied $($paths.Count) patches at $Root"
}

$MaterialPatches = @(
    "lib/scripts/material/modal_barrier_material.patch",
    "lib/scripts/material/navigation_drawer.patch",
    "lib/scripts/material/popup_menu.patch",
    "lib/scripts/material/refresh_indicator.patch",
    "lib/scripts/material/text_field.patch",
    "lib/scripts/material/app_bar.patch",
    "lib/scripts/material/flexible_space_bar.patch"
)

$BottomSheetAndroidPatch = "lib/scripts/bottom_sheet_android.patch"

# Upstream issue #1906
$BottomSheetIOSFlutterPatch = "lib/scripts/bottom_sheet_ios_flutter.patch"
$BottomSheetIOSPiliMaxPatch = "lib/scripts/bottom_sheet_ios_pilimax.patch"

# https://github.com/bggRGjQaUbCoE/PiliPlus/issues/1662
# handle bottom scroll event
$ScrollViewPatch = "lib/scripts/scroll_view.patch"

# Upstream issue #2106
$TextSelectionPatch = "lib/scripts/text_selection.patch"

# Upstream issue #1947
$NavigatorPatch = "lib/scripts/navigator.patch"

# Upstream issue #2107
$ImageAnimPatch = "lib/scripts/image_anim.patch"

# fix predictive back direction after popping a nested route
# (route below mounts the transition with a null back event during another
#  route's gesture; direction tween is never recomputed on later gestures)
$PredictiveBackPatch = "lib/scripts/predictive_back_page_transitions_builder.patch"

$LayoutBuilderPatch = "lib/scripts/layout_builder.patch"

# Upstream issue #2308
$NavigationDrawerPatch = "lib/scripts/navigation_drawer.patch"

$PopupMenuPatch = "lib/scripts/popup_menu.patch"

$FABPatch = "lib/scripts/fab.patch"

$SelectableRegionSelectionPatch = "lib/scripts/selectable_region.patch"

$ScrollPositionPatch = "lib/scripts/scroll_position.patch"

$ScrollablePatch = "lib/scripts/scrollable.patch"

$DraggableScrollableSheetPatch = "lib/scripts/draggable_scrollable_sheet.patch"

# Keep PiP-retained GetX controllers reusable after their route is removed.
$GetxLifecyclePatch = "lib/scripts/getx_lifecycle.patch"

# Restore Android predictive-back for standard GetPageRoute transitions.
$GetxPredictiveBackPatch = "lib/scripts/getx_predictive_back.patch"

# Keep PiliMax's bilingual subtitle API compatible with the native media-kit
# fork used by CI. The fork's native branch contains the platform fixes but
# does not include the secondary subtitle API used by the app.
$MediaKitSecondarySubtitlePatch = "lib/scripts/media_kit_secondary_subtitle.patch"

# Preserve the pinned media-kit fork while carrying the audited Linux texture
# lifecycle and Windows fullscreen restore fixes from the upstream video plugin.
$MediaKitNativeRenderFixesPatch = "lib/scripts/media_kit_native_render_fixes.patch"

# Add isolated EGL initialization and bounded software output to the same fork.
$MediaKitLinuxEglPatch = "lib/scripts/media_kit_linux_egl.patch"

# Keep the mask-region fork and adapt scaled rendering and small viewports.
$CanvasDanmakuRenderPatch = "lib/scripts/canvas_danmaku_render.patch"

# Export the nested scroll position type without replacing PiliMax's fork.
$NestedScrollPositionAliasPatch = "lib/scripts/nested_scroll_position_alias.patch"

# Keep the fallback for older nativeapi_flutter checkouts. 0.6.4 already
# handles all three additional drop target events.
$NativeApiFlutterDropRegionPatch = "lib/scripts/nativeapi_flutter_drop_region.patch"

# WebView 1.5 uses std::filesystem; do not raise every plugin's C++ standard.
$WebviewLinuxCxx17Patch = "lib/scripts/webview_all_linux_cxx17.patch"

$RefreshIndicatorPatch = "lib/scripts/refresh_indicator.patch"

# Expose the app's selective MediaQuery aspects on the pinned Flutter SDK.
$MediaQueryPatch = "lib/scripts/media_query.patch"
$DoubleTapGesturePatch = "lib/scripts/double_tap_gesture.patch"

# TODO: remove
# https://github.com/flutter/flutter/pull/183261
$SelectableRegionPatch = "lib/scripts/null_safety_for_selectable_region.patch"

# TODO: remove
# https://github.com/flutter/flutter/issues/90223
$ModalBarrierPatch = "lib/scripts/modal_barrier.patch"

# TODO: remove
# https://github.com/flutter/flutter/issues/182466
$MouseCursorPatch = "lib/scripts/mouse_cursor.patch"

$GeetestIOSPatch = "lib/scripts/geetest_ios.patch"

# Pub cache entries can survive between CI runs. Apply a dependency patch only
# when it is missing, and accept an exact reverse match as already applied.
function Apply-DependencyPatch {
    param(
        [Parameter(Mandatory = $true)][string]$PatchPath,
        [Parameter(Mandatory = $true)][string]$Description,
        [string]$Directory
    )

    $applyArgs = @("apply", "--ignore-space-change")
    if ($Directory) {
        $applyArgs += "--directory=$Directory"
    }
    & git @applyArgs --check -- $PatchPath *> $null
    $forwardCheckExit = $LASTEXITCODE
    if ($forwardCheckExit -eq 0) {
        & git @applyArgs -- $PatchPath
        $applyExit = $LASTEXITCODE
        if ($applyExit -eq 0) {
            Write-Host "$Description applied"
            return $true
        }
        Write-Error "failed to apply $Description (exit $applyExit)"
        return $false
    }

    & git @applyArgs --reverse --check -- $PatchPath *> $null
    $reverseCheckExit = $LASTEXITCODE
    if ($reverseCheckExit -eq 0) {
        Write-Host "$Description already applied"
        return $true
    }

    if ($Description -eq "$MediaKitSecondarySubtitlePatch to media-kit packages" -and
        (Test-MediaKitSecondarySubtitlePatchApplied -RepositoryRoot $MediaKitRepoRoot)) {
        Write-Host "$Description already applied (compatible cached implementation)"
        $global:LASTEXITCODE = 0
        return $true
    }

    # Newer webview_all_linux releases contain the same compile feature without
    # the comment carried by the local patch, so an exact reverse match fails.
    if ([System.IO.Path]::GetFileName($PatchPath) -eq "webview_all_linux_cxx17.patch" -and
        (Test-WebviewLinuxCxx17Support -PackageRoot $WebviewLinuxRoot)) {
        Write-Host "$Description already provided by the package"
        $global:LASTEXITCODE = 0
        return $true
    }

    if ([System.IO.Path]::GetFileName($PatchPath) -eq "nativeapi_flutter_drop_region.patch" -and
        (Test-NativeApiFlutterDropRegionApplied -PackageRoot $NativeApiFlutterRoot)) {
        Write-Host "$Description already provided by the package"
        $global:LASTEXITCODE = 0
        return $true
    }

    Write-Error "failed to apply ${Description}: patch matches neither the original nor the already-applied state"
    return $false
}

function Apply-AudioServicePatches {
    param(
        [Parameter(Mandatory = $true)][string]$PackageRoot,
        [Parameter(Mandatory = $true)][string]$Workspace
    )

    $checkoutRoot = & git -C $PackageRoot rev-parse --show-toplevel
    if ($LASTEXITCODE -ne 0) { throw "Unable to locate the audio_service Git checkout" }
    $packagePrefix = & git -C $PackageRoot rev-parse --show-prefix
    if ($LASTEXITCODE -ne 0) { throw "Unable to locate audio_service within its checkout" }
    $patches = @(
        "lib/scripts/audio_service_pending_intent.patch",
        "lib/scripts/audio_service_foreground_recovery.patch"
    )

    Push-Location -LiteralPath $checkoutRoot -ErrorAction Stop
    try {
        # From a subdirectory, git apply can skip every hunk and still exit 0.
        foreach ($patch in $patches) {
            if (-not (Apply-DependencyPatch -PatchPath (Join-Path $Workspace $patch) -Description "$patch to audio_service" -Directory $packagePrefix)) {
                throw "Unable to apply $patch"
            }
        }
        $javaDirectory = Join-Path $PackageRoot "android/src/main/java/com/ryanheise/audioservice"
        $serviceSource = Get-Content -LiteralPath (Join-Path $javaDirectory "AudioService.java") -Raw -ErrorAction Stop
        $pluginSource = Get-Content -LiteralPath (Join-Path $javaDirectory "AudioServicePlugin.java") -Raw -ErrorAction Stop
        if ($serviceSource.Contains("++customKeyCode") -or
            -not $serviceSource.Contains("buildCustomActionPendingIntent(String customAction)") -or
            -not $serviceSource.Contains("FOREGROUND_RECOVERY_TIMEOUT_MS") -or
            -not $pluginSource.Contains("pilimaxKeepForegroundDuringRecovery")) {
            throw "audio_service Android sources are missing the PendingIntent or foreground recovery patch"
        }
    } finally {
        Pop-Location
    }
}

function Test-MediaKitSecondarySubtitlePatchApplied {
    param([Parameter(Mandatory = $true)][string]$RepositoryRoot)

    $requiredMarkers = @(
        @{
            Path = "media_kit/lib/src/models/track.dart"
            Text = "final SubtitleTrack secondarySubtitle;"
        },
        @{
            Path = "media_kit/lib/src/player/native/player/real.dart"
            Text = "Future<void> setSecondarySubtitleTrack("
        },
        @{
            Path = "media_kit/lib/src/player/platform_player.dart"
            Text = "[PlatformPlayer.setSecondarySubtitleTrack] is not implemented"
        },
        @{
            Path = "media_kit_video/lib/src/subtitle/subtitle_view.dart"
            Text = "configuration.secondaryStyle"
        }
    )

    foreach ($marker in $requiredMarkers) {
        $path = Join-Path $RepositoryRoot $marker.Path
        if (-not (Test-Path $path)) {
            return $false
        }
        if (-not (Get-Content $path -Raw).Contains($marker.Text)) {
            return $false
        }
    }

    return $true
}

function Test-MediaKitNativeRenderFixesApplied {
    param([Parameter(Mandatory = $true)][string]$RepositoryRoot)

    $requiredMarkers = @(
        @{
            Path = "media_kit_video/linux/texture_gl.cc"
            Text = "glBlitFramebuffer(0, 0, required_width, required_height,"
        },
        @{
            Path = "media_kit_video/linux/texture_gl.cc"
            Text = "guint32 export_texture;"
        },
        @{
            Path = "media_kit_video/linux/CMakeLists.txt"
            Text = '"isolated_egl.cc"'
        },
        @{
            Path = "media_kit_video/linux/video_output.cc"
            Text = "isolated_egl_display_from_gdk()"
        },
        @{
            Path = "media_kit_video/linux/video_output.cc"
            Text = "software_size(width, height, SW_RENDERING_MAX_WIDTH,"
        },
        @{
            Path = "media_kit_video/windows/utils.cc"
            Text = "::GetWindowRect(window, &rect_before_fullscreen_);"
        }
    )

    foreach ($marker in $requiredMarkers) {
        $path = Join-Path $RepositoryRoot $marker.Path
        if (-not (Test-Path $path)) {
            return $false
        }
        if (-not (Get-Content $path -Raw).Contains($marker.Text)) {
            return $false
        }
    }

    return $true
}

function Test-NestedScrollPositionAliasApplied {
    param([Parameter(Mandatory = $true)][string]$PackageRoot)

    $sourcePath = Join-Path $PackageRoot "lib/src/extended_nested_scroll_view.dart"
    return (Test-Path $sourcePath) -and
        (Get-Content $sourcePath -Raw).Contains(
            "typedef NestedScrollPosition = _NestedScrollPosition;"
        )
}

function Test-WebviewLinuxCxx17Support {
    param([Parameter(Mandatory = $true)][string]$PackageRoot)

    $cmakePath = Join-Path $PackageRoot "linux/CMakeLists.txt"
    $environmentSourcePath = Join-Path $PackageRoot "linux/src/webview/webview_environment.cc"
    if (-not (Test-Path $cmakePath) -or -not (Test-Path $environmentSourcePath)) {
        return $false
    }

    $cmake = [System.IO.File]::ReadAllText($cmakePath)
    $environmentSource = [System.IO.File]::ReadAllText($environmentSourcePath)
    return $cmake.Contains('target_compile_features(${PLUGIN_NAME} PRIVATE cxx_std_17)') -and
        $environmentSource.Contains('#include <filesystem>')
}

function Test-NativeApiFlutterDropRegionApplied {
    param([Parameter(Mandatory = $true)][string]$PackageRoot)

    $path = Join-Path $PackageRoot "lib/src/widgets/drop_region.dart"
    if (-not (Test-Path $path)) { return $false }
    $content = [System.IO.File]::ReadAllText($path)
    return $content.Contains("case DropTargetValidatingEvent():") -and
        $content.Contains("case DropTargetReceivingEvent():") -and
        $content.Contains("case DropTargetFailedEvent():")
}

function Apply-MediaKitAndroidDownloadRetry {
    param([Parameter(Mandatory = $true)][string]$PackageRoot)

    $gradlePath = Join-Path $PackageRoot "android/build.gradle"
    if (-not (Test-Path $gradlePath)) {
        throw "media_kit Android build.gradle does not exist: $gradlePath"
    }

    $content = [System.IO.File]::ReadAllText($gradlePath)
    if ($content.Contains("def downloadWithRetry = { String url, File destination ->")) {
        if (-not $content.Contains("downloadWithRetry(fileInfo.url, destFile)")) {
            throw "media_kit Android build.gradle contains a partial download retry patch"
        }
        return
    }

    $lineEnding = if ($content.Contains("`r`n")) { "`r`n" } else { "`n" }
    $loopAnchor = "        filesToDownload.each { fileInfo ->"
    if (-not $content.Contains($loopAnchor)) {
        throw "media_kit Android build.gradle has an unexpected dependency loop"
    }
    $downloadBlock =
        "                destFile.withOutputStream { os ->" + $lineEnding +
        "                    os << new URL(fileInfo.url).openStream()" + $lineEnding +
        "                }"
    if (-not $content.Contains($downloadBlock)) {
        throw "media_kit Android build.gradle has an unexpected download command"
    }

    $helper = @'
        def downloadWithRetry = { String url, File destination ->
            int maxAttempts = 6
            Exception lastException = null
            for (int attempt = 1; attempt <= maxAttempts; attempt++) {
                File partFile = new File(destination.parentFile, "${destination.name}.part")
                try {
                    partFile.delete()
                    def connection = new URL(url).openConnection()
                    connection.setConnectTimeout(20000)
                    connection.setReadTimeout(120000)
                    connection.setUseCaches(false)
                    if (connection instanceof java.net.HttpURLConnection) {
                        int status = connection.responseCode
                        if (status >= 400 && status < 500 && status != 429) {
                            throw new GradleException("HTTP ${status} while downloading ${url}")
                        }
                        if (status == 429 || status >= 500) {
                            throw new java.io.IOException("HTTP ${status} while downloading ${url}")
                        }
                    }
                    def input = connection.inputStream
                    try {
                        partFile.withOutputStream { output -> output << input }
                    } finally {
                        input.close()
                    }
                    if (!partFile.renameTo(destination)) {
                        throw new java.io.IOException("Unable to move ${partFile} to ${destination}")
                    }
                    return
                } catch (GradleException exception) {
                    partFile.delete()
                    throw exception
                } catch (java.io.IOException exception) {
                    lastException = exception
                    partFile.delete()
                    if (attempt < maxAttempts) {
                        println "Transient download failure for ${url} (attempt ${attempt}/${maxAttempts}); retrying"
                        sleep(attempt * 10000L)
                    }
                }
            }
            throw new GradleException("Failed to download ${url} after ${maxAttempts} attempts", lastException)
        }
'@
    $helper = $helper -replace "`r?`n", $lineEnding
    $updated = $content.Replace($loopAnchor, $helper + $lineEnding + $loopAnchor)
    $updated = $updated.Replace(
        $downloadBlock,
        "                downloadWithRetry(fileInfo.url, destFile)"
    )
    if (-not $updated.Contains("downloadWithRetry(fileInfo.url, destFile)")) {
        throw "failed to replace media_kit Android download command"
    }
    [System.IO.File]::WriteAllText(
        $gradlePath,
        $updated,
        [System.Text.UTF8Encoding]::new($false)
    )
}

function Invoke-FlutterPubGetWithRetry {
    param([int]$MaxAttempts = 3)

    $retryPattern = '(?i)(502|503|504|bad gateway|service unavailable|gateway timeout|timed out|connection reset|could not resolve host|failed host lookup|unexpected end of file)'
    for ($attempt = 1; $attempt -le $MaxAttempts; $attempt++) {
        $pubGetOutput = @(& $FlutterExecutable pub get 2>&1)
        $pubGetExitCode = $LASTEXITCODE
        $pubGetOutput | ForEach-Object { Write-Host $_ }
        if ($pubGetExitCode -eq 0) {
            return 0
        }

        $pubGetText = $pubGetOutput -join "`n"
        if ($attempt -lt $MaxAttempts -and $pubGetText -match $retryPattern) {
            Write-Warning "flutter pub get failed with a transient network error; retrying ($attempt/$MaxAttempts)."
            Start-Sleep -Seconds ($attempt * 10)
            continue
        }
        return $pubGetExitCode
    }
    return 1
}

function Apply-MediaKitMacOSDownloadRetry {
    param([Parameter(Mandatory = $true)][string]$PackageRoot)

    $makefilePath = Join-Path $PackageRoot "macos/Makefile"
    if (-not (Test-Path $makefilePath)) {
        throw "media_kit macOS Makefile does not exist: $makefilePath"
    }
    $content = [System.IO.File]::ReadAllText($makefilePath)
    $lineEnding = if ($content.Contains("`r`n")) { "`r`n" } else { "`n" }
    $retryOptions = 'curl --fail --location --retry 8 --retry-all-errors --retry-delay 10 \' +
        $lineEnding + "`t`t" +
        '--retry-max-time 600 --connect-timeout 30 --max-time 300 \' +
        $lineEnding
    if ($content.Contains($retryOptions)) {
        return
    }
    $old = 'curl -L \' + $lineEnding
    $oldRetryOptions = 'curl --fail --location --retry 4 --retry-all-errors --retry-delay 2 \' +
        $lineEnding + "`t`t" +
        '--retry-max-time 180 --connect-timeout 20 --max-time 120 \' +
        $lineEnding
    if ($content.Contains($old)) {
        $updated = $content.Replace($old, $retryOptions)
    } elseif ($content.Contains($oldRetryOptions)) {
        $updated = $content.Replace($oldRetryOptions, $retryOptions)
    } else {
        throw "media_kit macOS Makefile has an unexpected curl command"
    }
    [System.IO.File]::WriteAllText(
        $makefilePath,
        $updated,
        [System.Text.UTF8Encoding]::new($false)
    )
}

function Apply-MediaKitLinuxMimallocDownloadRetry {
    param([Parameter(Mandatory = $true)][string]$PackageRoot)

    $packagePubspecPath = Join-Path $PackageRoot "pubspec.yaml"
    if (-not (Test-Path $packagePubspecPath)) {
        throw "media_kit_libs_linux pubspec.yaml does not exist: $packagePubspecPath"
    }
    $packagePubspec = [System.IO.File]::ReadAllText($packagePubspecPath)
    $versionMatch = [regex]::Match($packagePubspec, '(?m)^version:\s*"?([0-9]+\.[0-9]+\.[0-9]+)"?\s*$')
    if (-not $versionMatch.Success -or $versionMatch.Groups[1].Value -ne "1.2.1") {
        $actualVersion = if ($versionMatch.Success) { $versionMatch.Groups[1].Value } else { "unknown" }
        throw "unsupported media_kit_libs_linux version '$actualVersion'; expected 1.2.1 before applying the mimalloc retry patch"
    }

    $cmakePath = Join-Path $PackageRoot "linux/CMakeLists.txt"
    if (-not (Test-Path $cmakePath)) {
        throw "media_kit Linux CMakeLists.txt does not exist: $cmakePath"
    }

    $content = [System.IO.File]::ReadAllText($cmakePath)
    $expectedSourceMarkers = @(
        'set(MIMALLOC_URL "https://github.com/microsoft/mimalloc/archive/refs/tags/v2.1.2.tar.gz")',
        'set(MIMALLOC_MD5 "5179c8f5cf1237d2300e2d8559a7bc55")'
    )
    foreach ($marker in $expectedSourceMarkers) {
        if (-not $content.Contains($marker)) {
            throw "media_kit_libs_linux 1.2.1 CMakeLists.txt no longer matches the audited mimalloc source/hash: $marker"
        }
    }

    $patchMarker = "set(_pilimax_max_download_attempts 3)"
    $retryMarkers = @(
        'file(DOWNLOAD "${url}" "${_pilimax_temporary_archive}"',
        'STATUS _pilimax_download_status',
        'file(MD5 "${_pilimax_temporary_archive}" _pilimax_actual_md5)',
        'file(RENAME "${_pilimax_temporary_archive}" "${locationForArchive}")',
        'set(_pilimax_last_download_status "MD5 mismatch:',
        'message(FATAL_ERROR "Unable to download a verified mimalloc archive'
    )
    if ($content.Contains($patchMarker)) {
        foreach ($marker in $retryMarkers) {
            if (-not $content.Contains($marker)) {
                throw "media_kit Linux CMakeLists.txt contains an incomplete mimalloc retry patch; missing $marker"
            }
        }
        return
    }

    $lineEnding = if ($content.Contains("`r`n")) { "`r`n" } else { "`n" }
    $functionStart = "  function(download_and_verify url md5 locationForArchive)"
    $startIndex = $content.IndexOf($functionStart, [System.StringComparison]::Ordinal)
    if ($startIndex -lt 0 -or $startIndex -ne $content.LastIndexOf($functionStart, [System.StringComparison]::Ordinal)) {
        throw "media_kit Linux CMakeLists.txt must contain exactly one audited download verification function"
    }
    $functionEnd = "  endfunction()"
    $endIndex = $content.IndexOf($functionEnd, $startIndex, [System.StringComparison]::Ordinal)
    if ($endIndex -lt 0) {
        throw "media_kit Linux CMakeLists.txt download verification function is incomplete"
    }
    $endIndex += $functionEnd.Length

    $replacement = @'
  function(download_and_verify url md5 locationForArchive)
    if(EXISTS "${locationForArchive}")
      file(MD5 "${locationForArchive}" ARCHIVE_MD5)

      if(NOT md5 STREQUAL ARCHIVE_MD5)
        file(REMOVE "${locationForArchive}")
        message(STATUS "MD5 mismatch. File deleted.")
      endif()
    endif()

    if(NOT EXISTS "${locationForArchive}")
      set(_pilimax_max_download_attempts 3)
      set(_pilimax_download_attempt 1)
      set(_pilimax_attempts_used 0)
      set(_pilimax_integrity_mismatch_count 0)
      set(_pilimax_download_verified FALSE)
      set(_pilimax_last_download_status "not attempted")

      while(_pilimax_download_attempt LESS_EQUAL _pilimax_max_download_attempts AND
            NOT _pilimax_download_verified AND
            _pilimax_integrity_mismatch_count LESS 3)
        math(EXPR _pilimax_attempts_used "${_pilimax_attempts_used} + 1")
        set(_pilimax_temporary_archive "${locationForArchive}.part")
        file(REMOVE "${_pilimax_temporary_archive}")
        message(STATUS "Downloading archive (attempt ${_pilimax_download_attempt}/${_pilimax_max_download_attempts}) from ${url}...")
        file(DOWNLOAD "${url}" "${_pilimax_temporary_archive}"
          STATUS _pilimax_download_status
          TIMEOUT 90
          TLS_VERIFY ON
        )
        list(GET _pilimax_download_status 0 _pilimax_download_status_code)
        list(GET _pilimax_download_status 1 _pilimax_download_status_message)
        set(_pilimax_last_download_status "${_pilimax_download_status_code}: ${_pilimax_download_status_message}")

        if(_pilimax_download_status_code EQUAL 0)
          if(EXISTS "${_pilimax_temporary_archive}")
            file(MD5 "${_pilimax_temporary_archive}" _pilimax_actual_md5)
            if(md5 STREQUAL _pilimax_actual_md5)
              file(RENAME "${_pilimax_temporary_archive}" "${locationForArchive}")
              set(_pilimax_download_verified TRUE)
              message(STATUS "${locationForArchive} Verification successful.")
            else()
              math(EXPR _pilimax_integrity_mismatch_count "${_pilimax_integrity_mismatch_count} + 1")
              set(_pilimax_last_download_status "MD5 mismatch: expected ${md5}, got ${_pilimax_actual_md5}")
              message(STATUS "MD5 mismatch on attempt ${_pilimax_download_attempt}: expected ${md5}, got ${_pilimax_actual_md5}.")
            endif()
          else()
            set(_pilimax_last_download_status "download reported success without creating an archive")
            message(STATUS "Download attempt ${_pilimax_download_attempt} failed: ${_pilimax_last_download_status}")
          endif()
        else()
          message(STATUS "Download attempt ${_pilimax_download_attempt} failed: ${_pilimax_last_download_status}")
        endif()

        if(NOT _pilimax_download_verified)
          file(REMOVE "${_pilimax_temporary_archive}")
          if(_pilimax_download_attempt LESS _pilimax_max_download_attempts AND
             _pilimax_integrity_mismatch_count LESS 3)
            math(EXPR _pilimax_retry_delay "${_pilimax_download_attempt} * 10")
            message(STATUS "Retrying mimalloc download in ${_pilimax_retry_delay} seconds.")
            execute_process(COMMAND "${CMAKE_COMMAND}" -E sleep "${_pilimax_retry_delay}")
          endif()
        endif()

        math(EXPR _pilimax_download_attempt "${_pilimax_download_attempt} + 1")
      endwhile()

      if(NOT _pilimax_download_verified)
        file(REMOVE "${locationForArchive}" "${locationForArchive}.part")
        message(FATAL_ERROR "Unable to download a verified mimalloc archive after ${_pilimax_attempts_used} attempts. Last download status: ${_pilimax_last_download_status}")
      endif()
    endif()
  endfunction()
'@
    $replacement = $replacement -replace "`r?`n", $lineEnding
    $updated = $content.Substring(0, $startIndex) +
        $replacement +
        $content.Substring($endIndex)
    if (-not $updated.Contains($patchMarker)) {
        throw "failed to patch media_kit Linux mimalloc download logic"
    }
    foreach ($marker in $retryMarkers) {
        if (-not $updated.Contains($marker)) {
            throw "Linux mimalloc retry patch is incomplete after replacement; missing $marker"
        }
    }

    [System.IO.File]::WriteAllText(
        $cmakePath,
        $updated,
        [System.Text.UTF8Encoding]::new($false)
    )
}

if ($platform.ToLower() -eq "ios") {
    Invoke-CheckedPatchSet -Root $Workspace -Patches @($BottomSheetIOSPiliMaxPatch, $GeetestIOSPatch)
}

Set-Location -LiteralPath $Workspace -ErrorAction Stop
$pubGetStatus = Invoke-FlutterPubGetWithRetry
if ($pubGetStatus -ne 0) {
    Write-Error "flutter pub get failed (exit $pubGetStatus)"
    exit 1
}

$PackageConfigPath = Join-Path $Workspace ".dart_tool/package_config.json"
if (-not (Test-Path $PackageConfigPath)) {
    Write-Error "package config not found after flutter pub get: $PackageConfigPath"
    exit 1
}

try {
    $PackageConfig = Get-Content $PackageConfigPath -Raw | ConvertFrom-Json
    $MaterialPackage = $PackageConfig.packages |
        Where-Object { $_.name -eq "material_ui" } |
        Select-Object -First 1
    $CupertinoPackage = $PackageConfig.packages | Where-Object { $_.name -eq "cupertino_ui" } | Select-Object -First 1
    if ($null -eq $CupertinoPackage) { throw "cupertino_ui is missing from package_config.json" }
    $CupertinoRoot = ([System.Uri]$CupertinoPackage.rootUri).LocalPath
    if (-not (Test-Path $CupertinoRoot)) { throw "cupertino_ui directory is missing" }
    $GetPackage = $PackageConfig.packages |
        Where-Object { $_.name -eq "get" } |
        Select-Object -First 1
    $MediaKitPackage = $PackageConfig.packages |
        Where-Object { $_.name -eq "media_kit" } |
        Select-Object -First 1
    $MediaKitVideoPackage = $PackageConfig.packages |
        Where-Object { $_.name -eq "media_kit_video" } |
        Select-Object -First 1
    $CanvasPackage = $PackageConfig.packages |
        Where-Object { $_.name -eq "canvas_danmaku" } |
        Select-Object -First 1
    if ($null -eq $CanvasPackage) { throw "canvas_danmaku is missing from package_config.json" }
    $CanvasRoot = ([System.Uri]$CanvasPackage.rootUri).LocalPath
    if (-not (Test-Path $CanvasRoot)) { throw "canvas_danmaku directory is missing" }
    $NestedScrollPackage = $PackageConfig.packages |
        Where-Object { $_.name -eq "extended_nested_scroll_view" } |
        Select-Object -First 1
    $MediaKitAndroidVideoPackage = $PackageConfig.packages |
        Where-Object { $_.name -eq "media_kit_libs_android_video" } |
        Select-Object -First 1
    $MediaKitMacosVideoPackage = $PackageConfig.packages |
        Where-Object { $_.name -eq "media_kit_libs_macos_video" } |
        Select-Object -First 1
    $MediaKitLinuxPackage = $PackageConfig.packages |
        Where-Object { $_.name -eq "media_kit_libs_linux" } |
        Select-Object -First 1
    if ($null -eq $MaterialPackage) {
        throw "material_ui is missing from package_config.json"
    }
    $MaterialRoot = ([System.Uri]$MaterialPackage.rootUri).LocalPath
    if (-not (Test-Path $MaterialRoot)) {
        throw "material_ui directory does not exist: $MaterialRoot"
    }
    if ($null -eq $GetPackage) {
        throw "get is missing from package_config.json"
    }
    if ($null -eq $NestedScrollPackage) {
        throw "extended_nested_scroll_view is missing from package_config.json"
    }
    $NestedScrollRoot = ([System.Uri]$NestedScrollPackage.rootUri).LocalPath
    if (-not (Test-Path $NestedScrollRoot)) {
        throw "extended_nested_scroll_view directory does not exist: $NestedScrollRoot"
    }
    $GetRoot = ([System.Uri]$GetPackage.rootUri).LocalPath
    if (-not (Test-Path $GetRoot)) {
        throw "get directory does not exist: $GetRoot"
    }
    if ($null -eq $MediaKitPackage) {
        throw "media_kit is missing from package_config.json"
    }
    $MediaKitRoot = ([System.Uri]$MediaKitPackage.rootUri).LocalPath
    if (-not (Test-Path $MediaKitRoot)) {
        throw "media_kit directory does not exist: $MediaKitRoot"
    }
    if ($null -eq $MediaKitVideoPackage) {
        throw "media_kit_video is missing from package_config.json"
    }
    $MediaKitVideoRoot = ([System.Uri]$MediaKitVideoPackage.rootUri).LocalPath
    if (-not (Test-Path $MediaKitVideoRoot)) {
        throw "media_kit_video directory does not exist: $MediaKitVideoRoot"
    }
    $MediaKitRepoRoot = (& git -C $MediaKitRoot rev-parse --show-toplevel 2>$null).Trim()
    if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($MediaKitRepoRoot)) {
        throw "failed to locate media-kit git repository root"
    }
    $MediaKitVideoRepoRoot = (& git -C $MediaKitVideoRoot rev-parse --show-toplevel 2>$null).Trim()
    if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($MediaKitVideoRepoRoot)) {
        throw "failed to locate media-kit video git repository root"
    }
    if (-not [string]::Equals($MediaKitRepoRoot, $MediaKitVideoRepoRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "media_kit and media_kit_video are not from the same git repository"
    }

    $MediaKitMacosVideoRoot = $null
    $MediaKitAndroidVideoRoot = $null
    $AudioServiceRoot = $null
    $WebviewLinuxRoot = $null
    $NativeApiFlutterRoot = $null
    $NativeApiFlutterPackage = $PackageConfig.packages |
        Where-Object { $_.name -eq "nativeapi_flutter" } |
        Select-Object -First 1
    if ($null -eq $NativeApiFlutterPackage) {
        throw "nativeapi_flutter is missing from package_config.json"
    }
    $NativeApiFlutterRoot = ([System.Uri]$NativeApiFlutterPackage.rootUri).LocalPath
    if (-not (Test-Path $NativeApiFlutterRoot)) {
        throw "nativeapi_flutter directory does not exist: $NativeApiFlutterRoot"
    }
    if ($platform.ToLower() -eq "linux") {
        $WebviewLinuxPackage = $PackageConfig.packages |
            Where-Object { $_.name -eq "webview_all_linux" } |
            Select-Object -First 1
        if ($null -eq $WebviewLinuxPackage) {
            throw "webview_all_linux is missing from package_config.json"
        }
        $WebviewLinuxRoot = ([System.Uri]$WebviewLinuxPackage.rootUri).LocalPath
        if (-not (Test-Path $WebviewLinuxRoot)) {
            throw "webview_all_linux directory does not exist: $WebviewLinuxRoot"
        }
    }
    if ($platform.ToLower() -eq "android") {
        $AudioServicePackage = $PackageConfig.packages |
            Where-Object { $_.name -eq "audio_service" } |
            Select-Object -First 1
        if ($null -eq $AudioServicePackage) {
            throw "audio_service is missing from package_config.json"
        }
        $AudioServiceRoot = ([System.Uri]$AudioServicePackage.rootUri).LocalPath
        if (-not (Test-Path $AudioServiceRoot)) {
            throw "audio_service directory does not exist: $AudioServiceRoot"
        }
        if ($null -eq $MediaKitAndroidVideoPackage) {
            throw "media_kit_libs_android_video is missing from package_config.json"
        }
        $MediaKitAndroidVideoRoot = ([System.Uri]$MediaKitAndroidVideoPackage.rootUri).LocalPath
        if (-not (Test-Path $MediaKitAndroidVideoRoot)) {
            throw "media_kit_libs_android_video directory does not exist: $MediaKitAndroidVideoRoot"
        }
    }
    if ($platform.ToLower() -eq "macos") {
        if ($null -eq $MediaKitMacosVideoPackage) {
            throw "media_kit_libs_macos_video is missing from package_config.json"
        }
        $MediaKitMacosVideoRoot = ([System.Uri]$MediaKitMacosVideoPackage.rootUri).LocalPath
        if (-not (Test-Path $MediaKitMacosVideoRoot)) {
            throw "media_kit_libs_macos_video directory does not exist: $MediaKitMacosVideoRoot"
        }
    }
    $MediaKitLinuxRoot = $null
    if ($platform.ToLower() -eq "linux") {
        if ($null -eq $MediaKitLinuxPackage) {
            throw "media_kit_libs_linux is missing from package_config.json"
        }
        $MediaKitLinuxRoot = ([System.Uri]$MediaKitLinuxPackage.rootUri).LocalPath
        if (-not (Test-Path $MediaKitLinuxRoot)) {
            throw "media_kit_libs_linux directory does not exist: $MediaKitLinuxRoot"
        }
    }
} catch {
    Write-Error "failed to locate required dependency package: $($_.Exception.Message)"
    exit 1
}

$patches = @($ModalBarrierPatch, $TextSelectionPatch, $MouseCursorPatch,
            $ImageAnimPatch, $LayoutBuilderPatch, $NavigationDrawerPatch,
            $PopupMenuPatch, $FABPatch, $SelectableRegionPatch, $SelectableRegionSelectionPatch,
            $ScrollPositionPatch,
            $ScrollablePatch,
            $DraggableScrollableSheetPatch,
            $RefreshIndicatorPatch,
            $MediaQueryPatch, $DoubleTapGesturePatch, "lib/scripts/sliver_list.patch",
            "lib/scripts/sliver_persistent_header.patch")

switch ($platform.ToLower()) {
    "android" {
        $patches += $BottomSheetAndroidPatch
        $patches += $ScrollViewPatch
        $patches += $NavigatorPatch
        $patches += $PredictiveBackPatch
    }
    "ios" {
        $patches += $ScrollViewPatch
        $patches += $BottomSheetIOSFlutterPatch
        $patches += $NavigatorPatch
    }
}

Invoke-CheckedPatchSet -Root $FlutterRoot -Patches $patches -RequireClean

Set-Location -LiteralPath $MaterialRoot -ErrorAction Stop
foreach ($patch in $MaterialPatches) {
    $patchPath = Join-Path $Workspace $patch
    if (-not (Apply-DependencyPatch -PatchPath $patchPath -Description "$patch to material_ui")) {
        exit 1
    }
}

Set-Location -LiteralPath $CupertinoRoot -ErrorAction Stop
if (-not (Apply-DependencyPatch -PatchPath (Join-Path $Workspace "lib/scripts/cupertino/nav_bar.patch") -Description "Cupertino dynamic header compatibility")) { exit 1 }

Set-Location -LiteralPath $GetRoot -ErrorAction Stop
if (-not (Apply-DependencyPatch -PatchPath (Join-Path $Workspace $GetxLifecyclePatch) -Description "$GetxLifecyclePatch to get")) {
    exit 1
}
if (-not (Apply-DependencyPatch -PatchPath (Join-Path $Workspace $GetxPredictiveBackPatch) -Description "$GetxPredictiveBackPatch to get")) {
    exit 1
}

Set-Location -LiteralPath $CanvasRoot -ErrorAction Stop
if (-not (Apply-DependencyPatch -PatchPath (Join-Path $Workspace $CanvasDanmakuRenderPatch) -Description "$CanvasDanmakuRenderPatch to canvas_danmaku")) {
    exit 1
}

Set-Location -LiteralPath $MediaKitRepoRoot -ErrorAction Stop
if (-not (Apply-DependencyPatch -PatchPath (Join-Path $Workspace $MediaKitSecondarySubtitlePatch) -Description "$MediaKitSecondarySubtitlePatch to media-kit packages")) {
    exit 1
}
if (-not (Apply-DependencyPatch -PatchPath (Join-Path $Workspace $MediaKitNativeRenderFixesPatch) -Description "$MediaKitNativeRenderFixesPatch to media-kit packages")) {
    exit 1
}
if (-not (Apply-DependencyPatch -PatchPath (Join-Path $Workspace $MediaKitLinuxEglPatch) -Description "$MediaKitLinuxEglPatch to media-kit packages")) {
    exit 1
}
if (-not (Test-MediaKitNativeRenderFixesApplied -RepositoryRoot $MediaKitRepoRoot)) {
    Write-Error "media-kit native render fixes were not fully applied"
    exit 1
}
Push-Location -LiteralPath $NestedScrollRoot -ErrorAction Stop
try {
    if (-not (Test-NestedScrollPositionAliasApplied -PackageRoot $NestedScrollRoot) -and
        -not (Apply-DependencyPatch -PatchPath (Join-Path $Workspace $NestedScrollPositionAliasPatch) -Description "$NestedScrollPositionAliasPatch to extended_nested_scroll_view")) {
        exit 1
    }
    if (-not (Test-NestedScrollPositionAliasApplied -PackageRoot $NestedScrollRoot)) {
        Write-Error "extended_nested_scroll_view position alias was not applied"
        exit 1
    }
} finally {
    Pop-Location
}

Set-Location -LiteralPath $NativeApiFlutterRoot -ErrorAction Stop
if (-not (Test-NativeApiFlutterDropRegionApplied -PackageRoot $NativeApiFlutterRoot) -and
    -not (Apply-DependencyPatch -PatchPath (Join-Path $Workspace $NativeApiFlutterDropRegionPatch) -Description "$NativeApiFlutterDropRegionPatch to nativeapi_flutter")) {
    exit 1
}
if (-not (Test-NativeApiFlutterDropRegionApplied -PackageRoot $NativeApiFlutterRoot)) {
    Write-Error "nativeapi_flutter drop region compatibility was not applied"
    exit 1
}

if ($platform.ToLower() -eq "macos") {
    try {
        Apply-MediaKitMacOSDownloadRetry -PackageRoot $MediaKitMacosVideoRoot
    } catch {
        Write-Error "failed to add media-kit macOS download retries: $($_.Exception.Message)"
        exit 1
    }
}

if ($platform.ToLower() -eq "android") {
    try {
        Apply-AudioServicePatches -PackageRoot $AudioServiceRoot -Workspace $Workspace
    } catch {
        Write-Error "failed to patch audio_service: $($_.Exception.Message)"
        exit 1
    }
    try {
        Apply-MediaKitAndroidDownloadRetry -PackageRoot $MediaKitAndroidVideoRoot
    } catch {
        Write-Error "failed to add media-kit Android download retries: $($_.Exception.Message)"
        exit 1
    }
}

if ($platform.ToLower() -eq "linux") {
    Set-Location -LiteralPath $WebviewLinuxRoot -ErrorAction Stop
    if (-not (Apply-DependencyPatch -PatchPath (Join-Path $Workspace $WebviewLinuxCxx17Patch) -Description "$WebviewLinuxCxx17Patch to webview_all_linux")) {
        exit 1
    }
    try {
        Apply-MediaKitLinuxMimallocDownloadRetry -PackageRoot $MediaKitLinuxRoot
    } catch {
        Write-Error "failed to add media-kit Linux mimalloc download retries: $($_.Exception.Message)"
        exit 1
    }
}

Set-Location -LiteralPath $Workspace -ErrorAction Stop