// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Caskade';

  @override
  String get navHome => 'Home';

  @override
  String get navLibrary => 'Library';

  @override
  String get navRemote => 'Remote';

  @override
  String get navDevices => 'Devices';

  @override
  String get actionAppearance => 'Appearance…';

  @override
  String get tooltipDismissNotice => 'Dismiss notice';

  @override
  String get actionCancel => 'Cancel';

  @override
  String get actionClose => 'Close';

  @override
  String get actionClear => 'Clear';

  @override
  String get actionSend => 'Send';

  @override
  String get actionTryAgain => 'Try again';

  @override
  String get actionPlay => 'Play';

  @override
  String get actionStop => 'Stop';

  @override
  String get actionStopConfirm => 'Stop…';

  @override
  String get actionSyncNow => 'Sync now';

  @override
  String get actionWake => 'Wake';

  @override
  String get actionPair => 'Pair';

  @override
  String get actionPairPrompt => 'Pair…';

  @override
  String get actionForget => 'Forget';

  @override
  String get actionForgetPrompt => 'Forget…';

  @override
  String get actionOpenSettings => 'Open settings';

  @override
  String get tooltipClearSearch => 'Clear search';

  @override
  String get tooltipAddToFavourites => 'Add to favourites';

  @override
  String get tooltipRemoveFromFavourites => 'Remove from favourites';

  @override
  String get fallbackYourComputer => 'your computer';

  @override
  String get gameStatusInstalled => 'Installed';

  @override
  String get gameStatusAvailable => 'Ready to Install';

  @override
  String get gameStatusEmulated => 'Emulated';

  @override
  String get gameStatusMissing => 'Missing';

  @override
  String get libraryFilterAll => 'All Games';

  @override
  String get libraryFilterInstalled => 'Installed';

  @override
  String get libraryFilterRecentlyPlayed => 'Recently Played';

  @override
  String get libraryFilterEmulated => 'Emulated';

  @override
  String get libraryFilterFavourites => 'Favourites';

  @override
  String get librarySortRecentlyPlayed => 'Recently played';

  @override
  String get librarySortTitle => 'Title';

  @override
  String get librarySortPlaytime => 'Playtime';

  @override
  String get linkQualityLan => 'LAN';

  @override
  String get linkQualityDirect => 'Direct';

  @override
  String get linkQualityRelay => 'Relay';

  @override
  String get linkQualityReconnecting => 'Reconnecting';

  @override
  String get linkQualityOffline => 'Offline';

  @override
  String get deviceKindDesktop => 'Desktop';

  @override
  String get deviceKindLaptop => 'Laptop';

  @override
  String get deviceKindHandheld => 'Handheld';

  @override
  String get deviceKindTv => 'TV';

  @override
  String get statusStarting => 'Starting…';

  @override
  String get statusStopping => 'Stopping…';

  @override
  String get statusRunningNow => 'Running now';

  @override
  String get statusWaking => 'Waking…';

  @override
  String statusWakingElapsed(int seconds) {
    return 'Waking… ${seconds}s';
  }

  @override
  String get padActionUp => 'Up';

  @override
  String get padActionDown => 'Down';

  @override
  String get padActionLeft => 'Left';

  @override
  String get padActionRight => 'Right';

  @override
  String get padActionConfirm => 'Select (A)';

  @override
  String get padActionBack => 'Back (B)';

  @override
  String get padActionQuickLook => 'Quick look (X)';

  @override
  String get padActionSearch => 'Search (Y)';

  @override
  String get padActionMenu => 'Menu (Start)';

  @override
  String get padActionView => 'View (Select)';

  @override
  String get padActionTabPrev => 'Previous tab (LB)';

  @override
  String get padActionTabNext => 'Next tab (RB)';

  @override
  String get padActionPagePrev => 'Page up (LT)';

  @override
  String get padActionPageNext => 'Page down (RT)';

  @override
  String get padActionGuide => 'Guide';

  @override
  String get remoteViewHome => 'Home';

  @override
  String get remoteViewLibrary => 'Library';

  @override
  String get remoteViewCollections => 'Collections';

  @override
  String get remoteViewStore => 'Store';

  @override
  String get remoteViewSettings => 'Settings';

  @override
  String get playtimeNeverPlayed => 'Never played';

  @override
  String get playtimeUnderOneMinute => '< 1 min';

  @override
  String playtimeMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String playtimeHours(int hours) {
    return '${hours}h';
  }

  @override
  String playtimeHoursMinutes(int hours, int minutes) {
    return '${hours}h ${minutes}m';
  }

  @override
  String get playtimeZeroShort => '0m';

  @override
  String get homeInstanceControlsHeading => 'Instance controls';

  @override
  String get homeConsoleModeTitle => 'Console mode';

  @override
  String homeConsoleModeActiveSubtitle(String instanceName) {
    return 'Fullscreen pad layout active on $instanceName';
  }

  @override
  String homeConsoleModeDesktopSubtitle(String instanceName) {
    return 'Desktop window layout active on $instanceName';
  }

  @override
  String get homeActiveSessionControlsTitle => 'Active session controls';

  @override
  String get homeActiveSessionPermissionDenied =>
      'Notifications are turned off in system settings';

  @override
  String get homeActiveSessionSubtitle =>
      'Show an ongoing notification while a game is running';

  @override
  String get homeOpenRemote => 'Open remote';

  @override
  String get homeRecentlyPlayedShelf => 'Recently Played';

  @override
  String get homeDemoBadge => 'Demo';

  @override
  String homeSignedInSubtitle(String osLabel, String account) {
    return '$osLabel · Signed in as $account';
  }

  @override
  String homeWaitingForLan(String instanceName) {
    return 'Waiting for $instanceName to respond on LAN…';
  }

  @override
  String get homeConnecting => 'Connecting…';

  @override
  String get homeStartupFailure => 'Couldn’t load your devices';

  @override
  String get homeStartupHint => 'Check your network connection and try again.';

  @override
  String get homeNoNetwork =>
      'Connect to a network. Caskade will try again automatically.';

  @override
  String homeOfflineHint(String instanceName) {
    return 'Check that $instanceName is awake, connected to the network and running Caskade.';
  }

  @override
  String get homeEyebrowStarting => 'STARTING';

  @override
  String get homeEyebrowStopping => 'STOPPING';

  @override
  String get homeEyebrowNowPlaying => 'NOW PLAYING';

  @override
  String get homeEyebrowContinuePlaying => 'CONTINUE PLAYING';

  @override
  String get homeControlOnTv => 'Control on TV';

  @override
  String homePlayOnInstance(String instanceName) {
    return 'Play on $instanceName';
  }

  @override
  String get homeEmptyTitle => 'Pair with your Caskade PC';

  @override
  String get homeEmptyBody =>
      'Connect directly over your home network to browse your library, launch games, and drive console mode from your phone.';

  @override
  String get homePairDeviceButton => 'Pair a device';

  @override
  String get librarySearchHint => 'Search games, platforms, or genres';

  @override
  String get librarySortTooltip => 'Sort library';

  @override
  String get librarySyncingLabel => 'Syncing library…';

  @override
  String librarySyncingProgress(String synced, String total) {
    return 'Syncing library… $synced / $total';
  }

  @override
  String get libraryOfflineSnapshot => 'Offline snapshot';

  @override
  String get libraryCachedSingle => '1 cached';

  @override
  String libraryCachedCount(String count) {
    return '$count cached';
  }

  @override
  String libraryCachedFilteredCount(String visible, String cached) {
    return '$visible / $cached cached';
  }

  @override
  String get libraryNoMatchingGames => 'No games match that filter.';

  @override
  String get libraryQuickLookHeader => 'QUICK LOOK';

  @override
  String get libraryQuickLookOpenFullPageTooltip => 'Open full page';

  @override
  String get libraryQuickLookCloseTooltip => 'Close quick look';

  @override
  String get libraryQuickLookTitle => 'Quick look';

  @override
  String get libraryQuickLookEmptyBody =>
      'Select a game to inspect details, releases, and playtime.';

  @override
  String get gameDetailTitleFallback => 'Game details';

  @override
  String get gameDetailUnavailable => 'Game details are unavailable.';

  @override
  String gameDetailLaunchTarget(String releaseLabel) {
    return 'Launch target: $releaseLabel';
  }

  @override
  String gameDetailOfflineFallback(String instanceName) {
    return '$instanceName is offline. Showing cached summary details.';
  }

  @override
  String get gameDetailCachedFallback => 'Showing cached summary details.';

  @override
  String get gameDetailReleasesHeading => 'RELEASES';

  @override
  String get gameDetailInstallLaunchHeading => 'INSTALL & LAUNCH';

  @override
  String gameDetailReleasesCount(int count) {
    return '$count entries';
  }

  @override
  String gameDetailChooseReleasePrompt(String instanceName) {
    return 'Choose which release to launch on $instanceName.';
  }

  @override
  String get gameDetailPreferredBadge => 'Preferred';

  @override
  String get gameDetailAboutHeading => 'ABOUT';

  @override
  String get gameDetailPlaytimeHeading => 'PLAYTIME';

  @override
  String get gameDetailNoPlaytimeYet => 'No playtime recorded yet.';

  @override
  String gameDetailTotalPlaytime(String duration) {
    return 'Total recorded playtime: $duration.';
  }

  @override
  String get gameDetailRecentSessionsHeading => 'Recent sessions';

  @override
  String get gameDetailSavesAchievementsHeading => 'SAVES & ACHIEVEMENTS';

  @override
  String get gameDetailReadOnlyBadge => 'Read-only';

  @override
  String get gameDetailSavesHeading => 'Saves';

  @override
  String get gameDetailSavesOfflinePrompt =>
      'Connect to your Caskade PC to view save sync status.';

  @override
  String get gameDetailSavesEmpty =>
      'No save sync metadata cached for this game.';

  @override
  String gameDetailSaveSlotCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count save slots',
      one: '1 save slot',
    );
    return '$_temp0';
  }

  @override
  String gameDetailSyncedRelative(String relativeTime) {
    return 'Synced $relativeTime';
  }

  @override
  String get gameDetailNotSyncedYet => 'Not synced yet';

  @override
  String get gameDetailSavesReadOnlyNote =>
      'Read-only overview from your paired Caskade host. Manage saves on desktop.';

  @override
  String get gameDetailAchievementsHeading => 'Achievements';

  @override
  String get gameDetailAchievementsOfflinePrompt =>
      'Connect to your Caskade PC to view cached achievements.';

  @override
  String get gameDetailAchievementsEmpty =>
      'No cached achievement summary for this game.';

  @override
  String gameDetailAchievementsUnlocked(
    int unlocked,
    int total,
    int percentage,
  ) {
    return '$unlocked / $total unlocked ($percentage%)';
  }

  @override
  String get gameDetailRecentlyUnlockedHeading => 'Recently unlocked';

  @override
  String get relativeDateToday => 'Today';

  @override
  String get relativeDateYesterday => 'Yesterday';

  @override
  String relativeDateDaysAgo(int days) {
    return '$days days ago';
  }

  @override
  String relativeDateFull(int day, String month, int year) {
    String _temp0 = intl.Intl.selectLogic(month, {
      'jan': 'Jan',
      'feb': 'Feb',
      'mar': 'Mar',
      'apr': 'Apr',
      'may': 'May',
      'jun': 'Jun',
      'jul': 'Jul',
      'aug': 'Aug',
      'sep': 'Sep',
      'oct': 'Oct',
      'nov': 'Nov',
      'other': 'Dec',
    });
    return '$day $_temp0 $year';
  }

  @override
  String get relativeTimeJustNow => 'just now';

  @override
  String relativeTimeMinutesAgo(int minutes) {
    return '$minutes min ago';
  }

  @override
  String relativeTimeHoursAgo(int hours) {
    return '${hours}h ago';
  }

  @override
  String get relativeTimeYesterday => 'yesterday';

  @override
  String relativeTimeDaysAgo(int days) {
    return '$days days ago';
  }

  @override
  String get remoteNoConnectedInstance => 'No connected instance';

  @override
  String remoteControllingInstance(String instanceName) {
    return 'Controlling $instanceName';
  }

  @override
  String remoteInstanceOffline(String instanceName) {
    return '$instanceName is offline';
  }

  @override
  String remoteActionOnInstance(String action, String instanceName) {
    return '$action → $instanceName';
  }

  @override
  String remoteOpenedViewOnInstance(String view, String instanceName) {
    return 'Opened $view on $instanceName';
  }

  @override
  String remoteSubmittedOnInstance(String instanceName) {
    return 'Submitted on $instanceName';
  }

  @override
  String remoteClearedInputOnInstance(String instanceName) {
    return 'Cleared input → $instanceName';
  }

  @override
  String remoteSubmittedPreviewOnInstance(String preview, String instanceName) {
    return 'Submitted \"$preview\" → $instanceName';
  }

  @override
  String remoteTypedPreviewOnInstance(String preview, String instanceName) {
    return 'Typed \"$preview\" → $instanceName';
  }

  @override
  String get remoteSwitchedConsoleMode => 'Switched to console mode';

  @override
  String get remoteSwitchedDesktopMode => 'Switched to desktop mode';

  @override
  String get remotePageUp => 'Page up';

  @override
  String get remotePageDown => 'Page down';

  @override
  String get remotePreviousTab => 'Previous tab';

  @override
  String get remoteNextTab => 'Next tab';

  @override
  String get remoteNavigateUp => 'Navigate up';

  @override
  String get remoteNavigateDown => 'Navigate down';

  @override
  String get remoteNavigateLeft => 'Navigate left';

  @override
  String get remoteNavigateRight => 'Navigate right';

  @override
  String get remoteSelect => 'Select';

  @override
  String get remoteBack => 'Back';

  @override
  String get remoteQuickLook => 'Quick look';

  @override
  String get remoteSearch => 'Search';

  @override
  String get remoteView => 'View';

  @override
  String get remoteMenu => 'Menu';

  @override
  String get remoteGuide => 'Guide';

  @override
  String get remoteKeyboardButton => 'Keyboard…';

  @override
  String get remoteKeyboardSemantics => 'Keyboard';

  @override
  String keyboardSearchTitle(String targetName) {
    return 'Search $targetName';
  }

  @override
  String keyboardForTitle(String targetName) {
    return 'Keyboard for $targetName';
  }

  @override
  String get keyboardInstantSearchHint => 'Instant search filters as you type.';

  @override
  String keyboardSendHint(String targetName) {
    return 'Tap Send to forward text to $targetName.';
  }

  @override
  String get keyboardSearchFieldHint => 'Type a game title…';

  @override
  String keyboardTextFieldHint(String targetName) {
    return 'Type text for $targetName…';
  }

  @override
  String keyboardBytesRemaining(int count) {
    return '$count bytes remaining';
  }

  @override
  String get keyboardInstantSearchLabel => 'Instant search';

  @override
  String get devicesPairedHeading => 'Paired devices';

  @override
  String get devicesScanQrButton => 'Scan QR code…';

  @override
  String get devicesPairWithLinkButton => 'Pair with link…';

  @override
  String get devicesNoPairedEmpty =>
      'No paired devices yet. Pair with a nearby Caskade computer below, scan a QR code, or paste a pairing link.';

  @override
  String get devicesNearbyHeading => 'Nearby on your network';

  @override
  String get devicesNearbyDescription =>
      'Found automatically over local mDNS. Both devices show a 6-digit code to confirm.';

  @override
  String get devicesLookingForNearby => 'Looking for nearby Caskade instances…';

  @override
  String get devicesAboutLegalHeading => 'About & legal';

  @override
  String get devicesAboutTileTitle => 'About Caskade Companion';

  @override
  String get devicesAboutTileSubtitle =>
      'Version, privacy policy, and open-source licences';

  @override
  String devicesForgetDialogTitle(String deviceName) {
    return 'Forget $deviceName?';
  }

  @override
  String devicesForgetDialogBody(String deviceName) {
    return 'This ends the pairing with $deviceName. Nothing on either device is deleted, and you can pair again later.';
  }

  @override
  String devicesPlayingGame(String gameTitle) {
    return 'Playing $gameTitle';
  }

  @override
  String get devicesControlButton => 'Control';

  @override
  String get devicesActiveBadge => 'Active';

  @override
  String pairingCodeTitle(String deviceName) {
    return 'Pair with $deviceName';
  }

  @override
  String pairingCodeInstructions(String deviceName, String osLabel) {
    return 'Check that $deviceName ($osLabel) shows the same 6-digit code before confirming.';
  }

  @override
  String get pairingCodesMatch => 'Codes match';

  @override
  String get pairingLinkDialogTitle => 'Pair with link';

  @override
  String get pairingLinkDialogDescription =>
      'Paste a single-use pairing link from Settings → Devices in Caskade.';

  @override
  String get pairingLinkFieldHint => 'caskade://pair?t=caskadepair…';

  @override
  String get pairingInvalidLinkTitle => 'Invalid pairing link';

  @override
  String get pairingInvalidLinkDefaultMessage =>
      'That link does not look like a Caskade pairing link. Check that you copied the whole link.';

  @override
  String get pairingFallbackTarget => 'Caskade computer';

  @override
  String pairingConfirmTitle(String target) {
    return 'Pair with $target?';
  }

  @override
  String pairingConfirmDeepLinkBody(String target) {
    return 'You opened a Caskade pairing link for $target. Confirm to pair this device and allow library sync and remote control.';
  }

  @override
  String pairingConfirmQrBody(String target) {
    return 'You scanned a Caskade pairing QR code for $target. Confirm to pair this device and allow library sync and remote control.';
  }

  @override
  String get pairingPeerIdLabel => 'PEER ID';

  @override
  String get qrScannerTitle => 'Scan pairing QR code';

  @override
  String get qrScannerSubtitle =>
      'Point your camera at the QR code shown in Settings → Devices on your Caskade computer.';

  @override
  String get qrScannerNotCaskadeNotice =>
      'That QR code is not a Caskade pairing code. Point the camera at the QR code shown in Settings → Devices.';

  @override
  String get qrScannerPasteInstead => 'Paste link instead…';

  @override
  String get qrScannerCheckingCamera => 'Checking camera access…';

  @override
  String get qrScannerPermissionNeededBadge => 'Permission needed';

  @override
  String get qrScannerPermissionNeededTitle => 'Camera permission needed';

  @override
  String get qrScannerPermissionNeededBody =>
      'Allow camera access to scan a pairing QR code. Camera frames stay on this device and are never saved or sent anywhere.';

  @override
  String get qrScannerBlockedBadge => 'Camera blocked';

  @override
  String get qrScannerBlockedTitle => 'Camera access is turned off';

  @override
  String get qrScannerBlockedBody =>
      'Caskade does not have permission to use the camera. Enable camera access in system settings, or paste the pairing link instead.';

  @override
  String get qrScannerUnavailableBadge => 'Unavailable';

  @override
  String get qrScannerUnavailableTitle => 'Camera unavailable';

  @override
  String get qrScannerUnavailableBody =>
      'No camera is available on this device right now. Copy the pairing link from Caskade and paste it instead.';

  @override
  String get qrScannerCameraReady => 'Camera ready';

  @override
  String get qrScannerAlignHint => 'Align the QR code inside the frame';

  @override
  String get qrScannerLivePreviewSemantics => 'Live camera view';

  @override
  String stopGameDialogTitle(String gameTitle) {
    return 'Stop $gameTitle?';
  }

  @override
  String stopGameDialogBody(String gameTitle, String instanceName) {
    return 'This ends $gameTitle on $instanceName. Unsaved progress may be lost.';
  }

  @override
  String get stopGameKeepPlaying => 'Keep playing';

  @override
  String get identityRecoveryMissingTitle => 'Device identity missing';

  @override
  String get identityRecoveryUnavailableTitle => 'Device identity unavailable';

  @override
  String get identityRecoveryRepairingBadge => 'Re-pairing required';

  @override
  String get identityRecoveryBody =>
      'Your device identity could not be read. Regenerating it creates a new identity and requires re-pairing your Caskade PCs.';

  @override
  String get identityRecoveryConfirmButton => 'Regenerate identity';

  @override
  String launchWaitAwaitingHeadline(String instanceName) {
    return 'Waiting for $instanceName';
  }

  @override
  String launchWaitStartingHeadline(String gameTitle) {
    return 'Starting $gameTitle…';
  }

  @override
  String launchWaitAwaitingDetail(String instanceName) {
    return 'Check the screen on $instanceName — Caskade may be asking for an admin PIN, launch choice, or save conflict confirmation.';
  }

  @override
  String launchWaitStartingDetail(String instanceName) {
    return 'Waiting for $instanceName — check the screen if Caskade is asking for an admin PIN, launch choice, or save conflict.';
  }

  @override
  String get appearanceTitle => 'Appearance';

  @override
  String get appearanceThemeHeading => 'Theme';

  @override
  String get appearanceThemeSubtitle =>
      'Built-in Caskade palettes matched to the desktop app.';

  @override
  String get appearanceThemeNexusDescription =>
      'Indigo and cyan accents, glass panels, HUD frames, and a faint grid.';

  @override
  String get appearanceThemeCobaltDescription =>
      'Deep cobalt and clean white with pill controls and soft rounded panels.';

  @override
  String get appearanceThemeEmeraldDescription =>
      'Near-black and vivid emerald with crisp square tiles and bold accents.';

  @override
  String get appearanceThemeEngageDescription =>
      'Bright white and pale grey with playful red and teal accents.';

  @override
  String appearanceThemeSemantics(String themeName) {
    return '$themeName theme';
  }

  @override
  String get appearanceToneLight => 'Light';

  @override
  String get appearanceToneDark => 'Dark';

  @override
  String get appearanceAccentHeading => 'Accent colour';

  @override
  String appearanceAccentContrastBadge(String ratio) {
    return '$ratio:1 contrast';
  }

  @override
  String get appearanceAccentSubtitle =>
      'Accents keep at least 3:1 contrast against surfaces.';

  @override
  String get appearanceAccentThemeDefault => 'Theme default';

  @override
  String appearanceAccentSwatchSemantics(String swatchName) {
    return '$swatchName accent colour';
  }

  @override
  String appearanceAccentAdjustedNote(String themeName) {
    return 'Adjusted slightly to maintain >= 3:1 readability on $themeName.';
  }

  @override
  String get swatchIndigo => 'Indigo';

  @override
  String get swatchCyan => 'Cyan';

  @override
  String get swatchEmerald => 'Emerald';

  @override
  String get swatchCrimson => 'Crimson';

  @override
  String get swatchAmber => 'Amber';

  @override
  String get swatchViolet => 'Violet';

  @override
  String get swatchRose => 'Rose';

  @override
  String get swatchTeal => 'Teal';

  @override
  String get appearanceLayoutEffectsHeading => 'Layout & effects';

  @override
  String get appearanceCompactDensityTitle => 'Compact density';

  @override
  String get appearanceCompactDensitySubtitle =>
      'Tighter spacing and card padding to show more at once';

  @override
  String get appearanceReducedEffectsTitle => 'Reduced effects';

  @override
  String get appearanceReducedEffectsSubtitle =>
      'Turns off backdrop grid, glow washes, and HUD corner frames';

  @override
  String get appearanceLanguageHeading => 'Language';

  @override
  String get appearanceLanguageSubtitle =>
      'Changes update every screen immediately.';

  @override
  String get appearanceLanguageSystemDefault => 'System default';

  @override
  String get appearanceLanguageEnglishUk => 'English (UK)';

  @override
  String get appearanceLanguageSwedish => 'Svenska';

  @override
  String get appearancePreviewHeading => 'Preview';

  @override
  String get appearanceDemoModeTitle => 'Demo preview mode';

  @override
  String get appearanceDemoModeSubtitle =>
      'Use sample household devices instead of live connections';

  @override
  String get aboutTitle => 'About';

  @override
  String aboutLoadError(String error) {
    return 'Unable to load legal notices: $error';
  }

  @override
  String get aboutTagline => 'Local-first companion for your Caskade library';

  @override
  String aboutVersionOnly(String version) {
    return 'Version $version';
  }

  @override
  String aboutVersionWithBuild(String version, String buildNumber) {
    return 'Version $version (build $buildNumber)';
  }

  @override
  String get aboutNoTelemetryBadge => 'No telemetry';

  @override
  String aboutSpdxLicenceLabel(String licence) {
    return '$licence licence';
  }

  @override
  String get aboutPrivacyPolicyHeading => 'Privacy policy';

  @override
  String get aboutPrivacyPolicySubtitleFallback =>
      'Zero telemetry · Zero cloud';

  @override
  String get aboutPrivacyPolicySummary =>
      'Caskade Companion collects no personal data, runs no analytics or crash trackers, and uses no cloud servers or accounts. It speaks directly with the Caskade computers you pair on your own network.';

  @override
  String get aboutReadFullPrivacyPolicy => 'Read full privacy policy…';

  @override
  String get aboutLicenceHeading => 'Licence';

  @override
  String aboutLicenceDescription(String appName, String licence) {
    return '$appName is open-source software released under the $licence licence.';
  }

  @override
  String aboutViewSpdxLicence(String licence) {
    return 'View $licence licence…';
  }

  @override
  String get aboutThirdPartyLicencesHeading => 'Third-party licences';

  @override
  String aboutLicencesCountOfTotal(int filtered, int total) {
    return '$filtered of $total';
  }

  @override
  String get aboutSearchLicencesHint => 'Search packages, crates, or licences';

  @override
  String aboutFilterAll(int count) {
    return 'All ($count)';
  }

  @override
  String aboutFilterDart(int count) {
    return 'Flutter & Dart ($count)';
  }

  @override
  String aboutFilterRust(int count) {
    return 'Rust ($count)';
  }

  @override
  String aboutFilterFonts(int count) {
    return 'Fonts ($count)';
  }

  @override
  String get aboutBadgeDart => 'Dart';

  @override
  String get aboutBadgeRust => 'Rust';

  @override
  String get aboutBadgeFont => 'Font';

  @override
  String get aboutBadgeOther => 'Other';

  @override
  String get aboutNoBundledFonts =>
      'No bundled font licences are included in this build. Any bundled font families will appear here automatically.';

  @override
  String get aboutNoMatchingLicences => 'No matching third-party licences.';

  @override
  String get privacySectionZeroTelemetryHeading => 'Zero telemetry, zero cloud';

  @override
  String get privacySectionZeroTelemetryBody =>
      'Caskade Companion does not collect, store, sell, or share any personal information, usage analytics, advertising identifiers, or diagnostic telemetry. There is no Caskade account and no central cloud service.';

  @override
  String get privacySectionLocalDataHeading => 'What stays on your device';

  @override
  String get privacySectionLocalDataBody =>
      'Your device identity key (ed25519) and per-device pairing grants are stored strictly inside your operating system keychain (iOS Keychain or Android Keystore). Paired device metadata and the library view fetched from your own Caskade computer stay local to your device.';

  @override
  String get privacySectionCommunicationHeading => 'How devices communicate';

  @override
  String get privacySectionCommunicationBody =>
      'Caskade discovers nearby instances on your local network using mDNS (_caskade._udp) and connects over end-to-end encrypted iroh QUIC and TLS 1.3 streams (caskade/sync/1). If you opt in to remote relay routing on your host computer, only end-to-end encrypted traffic passes through the relay.';

  @override
  String get privacySectionPermissionsHeading => 'Permissions';

  @override
  String get privacySectionPermissionsBody =>
      'Local network access is used solely to find and control your paired Caskade computers. When you scan a pairing QR code, camera frames are processed exclusively on-device to decode the pairing link and are never saved or transmitted.';

  @override
  String get privacySectionRemovingDataHeading => 'Removing your data';

  @override
  String get privacySectionRemovingDataBody =>
      'You can revoke a pairing at any time with Forget on the Devices screen. Uninstalling Caskade Companion removes all locally stored data and pairing credentials from your device.';

  @override
  String appBarActiveInstanceSemantics(String instanceName, String status) {
    return '$instanceName, $status. Open Devices';
  }

  @override
  String get semanticsLoading => 'Loading';

  @override
  String get semanticsPairingInProgress => 'Pairing';

  @override
  String homeConnectionStatusButtonSemantics(String status) {
    return 'Connection status: $status. Open Devices';
  }

  @override
  String semanticsPlayGame(String gameTitle) {
    return 'Play $gameTitle';
  }

  @override
  String semanticsStopGame(String gameTitle) {
    return 'Stop $gameTitle';
  }

  @override
  String get devicesScanQrSemantics => 'Scan QR code';

  @override
  String get devicesPairWithLinkSemantics => 'Pair with link';

  @override
  String devicesPairDeviceSemantics(String deviceName) {
    return 'Pair with $deviceName';
  }

  @override
  String devicesForgetDeviceSemantics(String deviceName) {
    return 'Forget $deviceName';
  }

  @override
  String devicesControlDeviceSemantics(String deviceName) {
    return 'Control $deviceName';
  }

  @override
  String devicesWakeDeviceSemantics(String deviceName) {
    return 'Wake $deviceName';
  }

  @override
  String devicesSyncDeviceSemantics(String deviceName) {
    return 'Sync $deviceName';
  }

  @override
  String pairingCodeValueSemantics(String spacedDigits) {
    return 'Verification code: $spacedDigits';
  }

  @override
  String get qrScannerPasteInsteadSemantics => 'Paste link instead';

  @override
  String get aboutReadFullPrivacyPolicySemantics => 'Read full privacy policy';

  @override
  String aboutViewSpdxLicenceSemantics(String licence) {
    return 'View $licence licence';
  }

  @override
  String get actionPowerPrompt => 'Power…';

  @override
  String get actionSave => 'Save';

  @override
  String powerButtonSemantics(String instanceName) {
    return 'Power options for $instanceName';
  }

  @override
  String get powerSheetTitle => 'Power options';

  @override
  String powerRunningGameWarning(String gameTitle) {
    return '$gameTitle is running. Unsaved progress may be lost.';
  }

  @override
  String get powerActionSleep => 'Sleep';

  @override
  String powerActionSleepSubtitle(String instanceName) {
    return 'Put $instanceName to sleep';
  }

  @override
  String powerActionSleepSemantics(String instanceName) {
    return 'Put $instanceName to sleep';
  }

  @override
  String get powerActionRestart => 'Restart';

  @override
  String get powerActionRestartPrompt => 'Restart…';

  @override
  String powerActionRestartSubtitle(String instanceName) {
    return 'Restart $instanceName';
  }

  @override
  String powerActionRestartSemantics(String instanceName) {
    return 'Restart $instanceName';
  }

  @override
  String get powerActionShutdown => 'Shut down';

  @override
  String get powerActionShutdownPrompt => 'Shut down…';

  @override
  String powerActionShutdownSubtitle(String instanceName) {
    return 'Turn off $instanceName';
  }

  @override
  String powerActionShutdownSemantics(String instanceName) {
    return 'Shut down $instanceName';
  }

  @override
  String powerConfirmRestartTitle(String instanceName) {
    return 'Restart $instanceName?';
  }

  @override
  String powerConfirmRestartBody(String instanceName) {
    return 'Restart $instanceName now? Your connection will drop until it starts up again.';
  }

  @override
  String powerConfirmShutdownTitle(String instanceName) {
    return 'Shut down $instanceName?';
  }

  @override
  String powerConfirmShutdownBody(String instanceName) {
    return 'Shut down $instanceName now? You can wake it later with Wake-on-LAN.';
  }

  @override
  String devicesWolMacAuto(String macAddress) {
    return 'Wake-on-LAN: $macAddress · Learned automatically';
  }

  @override
  String devicesWolMacManual(String macAddress) {
    return 'Wake-on-LAN: $macAddress · Manual';
  }

  @override
  String devicesWolMacSaved(String macAddress) {
    return 'Wake-on-LAN: $macAddress';
  }

  @override
  String devicesWakeMacButtonSemantics(String deviceName) {
    return 'Edit Wake-on-LAN MAC address for $deviceName';
  }

  @override
  String get devicesWolDialogTitle => 'Wake-on-LAN address';

  @override
  String devicesWolDialogBody(String deviceName) {
    return 'Caskade learns the MAC address for $deviceName automatically when connected. Enter an address below to override it.';
  }

  @override
  String get devicesWolDialogFieldLabel => 'MAC address';

  @override
  String get devicesWolDialogFieldHint => 'aa:bb:cc:dd:ee:ff';

  @override
  String get devicesWolUseAutomatic => 'Use automatic';

  @override
  String get devicesWolInvalidMac =>
      'Enter a valid MAC address such as aa:bb:cc:dd:ee:ff.';

  @override
  String get installQueueTitle => 'Install queue';

  @override
  String installQueueButtonSemantics(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Install queue, $count requests waiting',
      one: 'Install queue, 1 request waiting',
      zero: 'Install queue',
    );
    return '$_temp0';
  }

  @override
  String get installQueueEmptyTitle => 'Nothing waiting to install';

  @override
  String get installQueueEmptyBody =>
      'Scan a game QR code or add a download link. If your computer is offline, Caskade keeps the request here and sends it when the computer is back.';

  @override
  String get installQueueScanButton => 'Scan QR code…';

  @override
  String get installQueueAddUrlButton => 'Add URL…';

  @override
  String get installQueueClearCompleted => 'Clear completed';

  @override
  String get installQueueClearAll => 'Clear all…';

  @override
  String get installQueueClearAllTitle => 'Clear the install queue?';

  @override
  String get installQueueClearAllBody =>
      'This removes every install request saved on this phone. Requests already sent stay on your computer until you confirm or dismiss them there.';

  @override
  String get installQueueClearAllConfirm => 'Clear all';

  @override
  String get installQueueMoreActions => 'More actions';

  @override
  String installQueueItemActions(String label) {
    return 'Actions for $label';
  }

  @override
  String get installQueueSendAll => 'Send all';

  @override
  String get installQueueSendNow => 'Send now';

  @override
  String get installQueueChangeDevice => 'Change device…';

  @override
  String get installQueueMoveToTop => 'Move to top';

  @override
  String get installQueueRemove => 'Remove';

  @override
  String get installQueueUnknownDevice => 'Unpaired device';

  @override
  String get installQueueDeviceSelectTitle => 'Choose a device';

  @override
  String get installQueueStatusQueued => 'Queued';

  @override
  String get installQueueStatusSending => 'Sending';

  @override
  String get installQueueStatusSent => 'Sent';

  @override
  String get installQueueStatusFailed => 'Failed';

  @override
  String installQueueAddedAt(String time) {
    return 'Added $time';
  }

  @override
  String get installQueueErrorUnreachable =>
      'Could not reach the computer. Caskade sends it when the computer is back.';

  @override
  String get installQueueErrorNotAccepting =>
      'The computer is not taking install requests. Turn on remote control there, sign in with an account that may install games, or update Caskade.';

  @override
  String get installQueueErrorDisabled =>
      'Remote control is turned off on the computer.';

  @override
  String get installQueueErrorForbidden =>
      'The account signed in on the computer may not install games.';

  @override
  String get installQueueErrorInvalidUrl =>
      'The computer cannot install from this link.';

  @override
  String get installQueueErrorUnavailable =>
      'The computer could not take the request. Try again.';

  @override
  String get installQueueErrorRefused => 'The computer refused the request.';

  @override
  String get installQueueErrorUnknownDevice =>
      'That computer is no longer paired. Choose another device.';

  @override
  String installQueueReconnectPrompt(int count, String deviceName) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$deviceName is back. Send its $count waiting installs?',
      one: '$deviceName is back. Send its waiting install?',
    );
    return '$_temp0';
  }

  @override
  String get installQueueReconnectDismiss => 'Not now';

  @override
  String installQueueSentCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Sent $count install requests.',
      one: 'Sent 1 install request.',
      zero: 'Nothing was sent.',
    );
    return '$_temp0';
  }

  @override
  String installResultSent(String deviceName) {
    return 'Sent to $deviceName. Confirm the install there.';
  }

  @override
  String installResultQueuedOffline(String deviceName) {
    return '$deviceName is offline. Saved to the install queue.';
  }

  @override
  String installResultQueuedNotAccepting(String deviceName) {
    return '$deviceName is not taking install requests right now. Saved to the install queue.';
  }

  @override
  String installResultRefused(String deviceName, String reason) {
    return '$deviceName did not take the request. $reason';
  }

  @override
  String get installResultDuplicate =>
      'That link is already waiting in the install queue.';

  @override
  String get installResultViewQueue => 'View queue';

  @override
  String get installConfirmTitle => 'Install this game?';

  @override
  String get installConfirmBody =>
      'Caskade on your computer asks you to confirm before anything downloads.';

  @override
  String installConfirmWebSource(String host) {
    return 'Download from $host';
  }

  @override
  String get installConfirmMagnetSource => 'Magnet link';

  @override
  String get installConfirmNameLabel => 'Name (optional)';

  @override
  String get installConfirmTargetHeading => 'Install on';

  @override
  String installConfirmSend(String deviceName) {
    return 'Send to $deviceName';
  }

  @override
  String get installConfirmQueue => 'Add to queue';

  @override
  String installConfirmOfflineNote(String deviceName) {
    return '$deviceName is offline. Caskade saves the request and sends it when the computer is back.';
  }

  @override
  String installConfirmNotAcceptingNote(String deviceName) {
    return '$deviceName is not taking install requests right now. Caskade saves the request so you can send it later.';
  }

  @override
  String get installConfirmNoDevices =>
      'Pair a computer first to install games on it.';

  @override
  String get installUrlDialogTitle => 'Add a download link';

  @override
  String get installUrlDialogBody =>
      'Paste an https, http or magnet link, or a caskade://install link.';

  @override
  String get installUrlFieldLabel => 'Link';

  @override
  String get installUrlFieldHint => 'https://…';

  @override
  String get installUrlContinue => 'Continue…';

  @override
  String get installLinkErrorEmpty => 'Enter a link to install from.';

  @override
  String get installLinkErrorTooLong => 'That link is too long to send.';

  @override
  String get installLinkErrorMalformed => 'That does not look like a link.';

  @override
  String get installLinkErrorLocalPath =>
      'Caskade cannot install from a file path. Use a web or magnet link.';

  @override
  String get installLinkErrorInvalidWebUrl =>
      'That web link needs a host and must not include a user name or password.';

  @override
  String get installLinkErrorMagnetWithoutHash =>
      'A magnet link needs a BitTorrent info hash (xt=urn:btih:…).';

  @override
  String get installLinkErrorInvalidDeepLink =>
      'A caskade://install link needs one ?url= with a web or magnet link.';

  @override
  String get installLinkErrorUnsupportedScheme =>
      'Caskade can install from https, http and magnet links only.';

  @override
  String get installLinkInvalidTitle => 'Cannot install from this link';

  @override
  String get qrScannerInstallTitle => 'Scan QR code';

  @override
  String get qrScannerInstallSubtitle =>
      'Point your camera at a game install QR code or a Caskade pairing code.';

  @override
  String get qrScannerNotInstallNotice =>
      'That QR code is not a game download link or a Caskade pairing code.';

  @override
  String get qrScannerAddUrlInstead => 'Add URL instead…';

  @override
  String get qrScannerAddUrlInsteadSemantics => 'Add URL instead';

  @override
  String get streamToPhone => 'Stream to this phone';

  @override
  String get streamSetUpPrompt => 'Set up streaming…';

  @override
  String get streamSetUpSemantics => 'Set up streaming';

  @override
  String streamSheetIntro(String gameTitle, String instanceName) {
    return 'Moonlight plays $gameTitle from $instanceName on this phone, over your home network.';
  }

  @override
  String get streamStepGetMoonlight => 'Get Moonlight, the free streaming app.';

  @override
  String get streamMoonlightInstalled => 'Moonlight is installed.';

  @override
  String get streamActionGetMoonlight => 'Get Moonlight';

  @override
  String streamStepChoosePc(String instanceName) {
    return 'Open Moonlight and choose $instanceName.';
  }

  @override
  String get streamActionOpenMoonlight => 'Open Moonlight';

  @override
  String get streamStepEnterCode =>
      'Moonlight shows a four-digit code. Enter it here.';

  @override
  String streamStepEnterCodeOnHost(String instanceName) {
    return 'Moonlight shows a four-digit code. Enter it on $instanceName in Settings → Streaming.';
  }

  @override
  String get streamCodeLabel => 'Code from Moonlight';

  @override
  String streamPaired(String instanceName) {
    return 'Moonlight is paired with $instanceName.';
  }

  @override
  String get streamStepStart => 'Then press Stream to play.';

  @override
  String streamStepChooseGame(String appName) {
    return 'Then choose $appName in Moonlight.';
  }

  @override
  String get streamActionStream => 'Stream';

  @override
  String get streamIosNote =>
      'On iPhone and iPad, Caskade can\'t open Moonlight for you yet.';

  @override
  String get streamCouldNotOpen => 'Couldn\'t open Moonlight. Is it installed?';

  @override
  String get streamCouldNotOpenStore => 'Couldn\'t open the app store.';

  @override
  String get streamPairErrorInvalidCode => 'The code is four digits.';

  @override
  String streamPairErrorNoRequest(String instanceName) {
    return '$instanceName isn\'t waiting for a code. Choose $instanceName in Moonlight first.';
  }

  @override
  String streamPairErrorSeveral(String instanceName) {
    return 'Several devices are pairing with $instanceName. Enter the code on $instanceName in Settings → Streaming.';
  }

  @override
  String streamPairErrorNotHosting(String instanceName) {
    return '$instanceName isn\'t hosting streams right now.';
  }

  @override
  String streamPairErrorForbidden(String instanceName) {
    return 'Only an admin can pair Moonlight. Sign in as an admin on $instanceName, or enter the code there.';
  }

  @override
  String streamPairErrorDisabled(String instanceName) {
    return '$instanceName doesn\'t take remote control requests. Enter the code there instead.';
  }

  @override
  String get streamPairErrorGeneric => 'Couldn\'t pair Moonlight. Try again.';
}
