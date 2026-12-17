import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_sv.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('sv'),
  ];

  /// Application display name shown in the main app bar on Home and OS task switcher.
  ///
  /// In en, this message translates to:
  /// **'Caskade'**
  String get appTitle;

  /// Bottom navigation and rail label for the Home / Now Playing tab.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get navHome;

  /// Bottom navigation, rail, and app bar title for the Library tab.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get navLibrary;

  /// Bottom navigation, rail, and app bar title for the Remote controller tab.
  ///
  /// In en, this message translates to:
  /// **'Remote'**
  String get navRemote;

  /// Bottom navigation, rail, and app bar title for the Devices tab.
  ///
  /// In en, this message translates to:
  /// **'Devices'**
  String get navDevices;

  /// Tooltip on the app bar button that opens the Appearance customisation sheet.
  ///
  /// In en, this message translates to:
  /// **'Appearance…'**
  String get actionAppearance;

  /// Tooltip on the close button for inline error and status notice banners.
  ///
  /// In en, this message translates to:
  /// **'Dismiss notice'**
  String get tooltipDismissNotice;

  /// Standard cancel button label in dialogs, sheets, and wake-in-progress controls.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get actionCancel;

  /// Tooltip and button label to close a dialog or modal sheet.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get actionClose;

  /// Button label to clear the text input in the keyboard entry sheet.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get actionClear;

  /// Button label to submit text from the keyboard entry sheet to the connected Caskade host.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get actionSend;

  /// Button label to retry loading legal notices or requesting camera permission.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get actionTryAgain;

  /// Primary verb to launch a game immediately.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get actionPlay;

  /// Confirmation button verb to stop a running game.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get actionStop;

  /// Button label with ellipsis because it opens the stop-game confirmation dialog.
  ///
  /// In en, this message translates to:
  /// **'Stop…'**
  String get actionStopConfirm;

  /// Button label to trigger an immediate library sync with the paired host.
  ///
  /// In en, this message translates to:
  /// **'Sync now'**
  String get actionSyncNow;

  /// Button label to send a Wake-on-LAN packet to an offline paired computer.
  ///
  /// In en, this message translates to:
  /// **'Wake'**
  String get actionWake;

  /// Confirmation button label to pair with a Caskade computer.
  ///
  /// In en, this message translates to:
  /// **'Pair'**
  String get actionPair;

  /// Button label with ellipsis that starts the 6-digit code pairing sheet for a nearby device.
  ///
  /// In en, this message translates to:
  /// **'Pair…'**
  String get actionPairPrompt;

  /// Confirmation button verb ending a device pairing without deleting anything.
  ///
  /// In en, this message translates to:
  /// **'Forget'**
  String get actionForget;

  /// Button label with ellipsis that opens the Forget device confirmation dialog.
  ///
  /// In en, this message translates to:
  /// **'Forget…'**
  String get actionForgetPrompt;

  /// Button label to open OS system settings when camera permission is permanently denied.
  ///
  /// In en, this message translates to:
  /// **'Open settings'**
  String get actionOpenSettings;

  /// Tooltip on the clear icon inside search input fields.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get tooltipClearSearch;

  /// Tooltip on the star icon when the game is not yet marked as a favourite.
  ///
  /// In en, this message translates to:
  /// **'Add to favourites'**
  String get tooltipAddToFavourites;

  /// Tooltip on the star icon when the game is already marked as a favourite.
  ///
  /// In en, this message translates to:
  /// **'Remove from favourites'**
  String get tooltipRemoveFromFavourites;

  /// Fallback noun phrase used when no active paired computer name is available.
  ///
  /// In en, this message translates to:
  /// **'your computer'**
  String get fallbackYourComputer;

  /// Game status badge label indicating the game is installed locally on the host.
  ///
  /// In en, this message translates to:
  /// **'Installed'**
  String get gameStatusInstalled;

  /// Game status badge label indicating the game is owned and ready to install.
  ///
  /// In en, this message translates to:
  /// **'Ready to Install'**
  String get gameStatusAvailable;

  /// Game status badge label indicating the game runs through an emulator.
  ///
  /// In en, this message translates to:
  /// **'Emulated'**
  String get gameStatusEmulated;

  /// Game status badge label indicating the game's files are missing on the host.
  ///
  /// In en, this message translates to:
  /// **'Missing'**
  String get gameStatusMissing;

  /// Title Case Library filter chip showing every game in the library.
  ///
  /// In en, this message translates to:
  /// **'All Games'**
  String get libraryFilterAll;

  /// Title Case Library filter chip showing installed games.
  ///
  /// In en, this message translates to:
  /// **'Installed'**
  String get libraryFilterInstalled;

  /// Title Case Library filter chip showing games that have been played.
  ///
  /// In en, this message translates to:
  /// **'Recently Played'**
  String get libraryFilterRecentlyPlayed;

  /// Title Case Library filter chip showing emulated games.
  ///
  /// In en, this message translates to:
  /// **'Emulated'**
  String get libraryFilterEmulated;

  /// Title Case Library filter chip showing favourite games.
  ///
  /// In en, this message translates to:
  /// **'Favourites'**
  String get libraryFilterFavourites;

  /// Sort option ordering games by most recently played first.
  ///
  /// In en, this message translates to:
  /// **'Recently played'**
  String get librarySortRecentlyPlayed;

  /// Sort option ordering games alphabetically by title.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get librarySortTitle;

  /// Sort option ordering games by longest playtime first.
  ///
  /// In en, this message translates to:
  /// **'Playtime'**
  String get librarySortPlaytime;

  /// Connection status badge for a local-network LAN connection.
  ///
  /// In en, this message translates to:
  /// **'LAN'**
  String get linkQualityLan;

  /// Connection status badge for a direct peer-to-peer connection.
  ///
  /// In en, this message translates to:
  /// **'Direct'**
  String get linkQualityDirect;

  /// Connection status badge for an end-to-end encrypted relay connection.
  ///
  /// In en, this message translates to:
  /// **'Relay'**
  String get linkQualityRelay;

  /// Connection status badge shown while restoring a connection to a paired host.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting'**
  String get linkQualityReconnecting;

  /// Connection status badge indicating the paired host is unreachable.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get linkQualityOffline;

  /// Device form-factor label for a desktop computer.
  ///
  /// In en, this message translates to:
  /// **'Desktop'**
  String get deviceKindDesktop;

  /// Device form-factor label for a laptop computer.
  ///
  /// In en, this message translates to:
  /// **'Laptop'**
  String get deviceKindLaptop;

  /// Device form-factor label for a handheld gaming PC.
  ///
  /// In en, this message translates to:
  /// **'Handheld'**
  String get deviceKindHandheld;

  /// Device form-factor label for a living-room TV PC or console.
  ///
  /// In en, this message translates to:
  /// **'TV'**
  String get deviceKindTv;

  /// Status badge and button label while a remote game launch is in progress.
  ///
  /// In en, this message translates to:
  /// **'Starting…'**
  String get statusStarting;

  /// Status badge and button label while stopping a running game is in progress.
  ///
  /// In en, this message translates to:
  /// **'Stopping…'**
  String get statusStopping;

  /// Status badge indicating a game is currently running on the active host.
  ///
  /// In en, this message translates to:
  /// **'Running now'**
  String get statusRunningNow;

  /// Status badge shown immediately after sending a Wake-on-LAN packet.
  ///
  /// In en, this message translates to:
  /// **'Waking…'**
  String get statusWaking;

  /// Status badge showing elapsed seconds while waiting for a host to wake over LAN.
  ///
  /// In en, this message translates to:
  /// **'Waking… {seconds}s'**
  String statusWakingElapsed(int seconds);

  /// Display label for the D-pad Up action in remote status feedback.
  ///
  /// In en, this message translates to:
  /// **'Up'**
  String get padActionUp;

  /// Display label for the D-pad Down action in remote status feedback.
  ///
  /// In en, this message translates to:
  /// **'Down'**
  String get padActionDown;

  /// Display label for the D-pad Left action in remote status feedback.
  ///
  /// In en, this message translates to:
  /// **'Left'**
  String get padActionLeft;

  /// Display label for the D-pad Right action in remote status feedback.
  ///
  /// In en, this message translates to:
  /// **'Right'**
  String get padActionRight;

  /// Display label for the A button confirm action in remote status feedback.
  ///
  /// In en, this message translates to:
  /// **'Select (A)'**
  String get padActionConfirm;

  /// Display label for the B button back action in remote status feedback.
  ///
  /// In en, this message translates to:
  /// **'Back (B)'**
  String get padActionBack;

  /// Display label for the X button quick look action in remote status feedback.
  ///
  /// In en, this message translates to:
  /// **'Quick look (X)'**
  String get padActionQuickLook;

  /// Display label for the Y button search action in remote status feedback.
  ///
  /// In en, this message translates to:
  /// **'Search (Y)'**
  String get padActionSearch;

  /// Display label for the Start / Menu action in remote status feedback.
  ///
  /// In en, this message translates to:
  /// **'Menu (Start)'**
  String get padActionMenu;

  /// Display label for the Select / View action in remote status feedback.
  ///
  /// In en, this message translates to:
  /// **'View (Select)'**
  String get padActionView;

  /// Display label for the LB previous-tab action in remote status feedback.
  ///
  /// In en, this message translates to:
  /// **'Previous tab (LB)'**
  String get padActionTabPrev;

  /// Display label for the RB next-tab action in remote status feedback.
  ///
  /// In en, this message translates to:
  /// **'Next tab (RB)'**
  String get padActionTabNext;

  /// Display label for the LT page-up action in remote status feedback.
  ///
  /// In en, this message translates to:
  /// **'Page up (LT)'**
  String get padActionPagePrev;

  /// Display label for the RT page-down action in remote status feedback.
  ///
  /// In en, this message translates to:
  /// **'Page down (RT)'**
  String get padActionPageNext;

  /// Display label for the Guide button action that brings Caskade back over a game.
  ///
  /// In en, this message translates to:
  /// **'Guide'**
  String get padActionGuide;

  /// Quick-jump chip label on Remote for opening the Home view on desktop Caskade.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get remoteViewHome;

  /// Quick-jump chip label on Remote for opening the Library view on desktop Caskade.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get remoteViewLibrary;

  /// Quick-jump chip label on Remote for opening the Collections view on desktop Caskade.
  ///
  /// In en, this message translates to:
  /// **'Collections'**
  String get remoteViewCollections;

  /// Quick-jump chip label on Remote for opening the Store view on desktop Caskade.
  ///
  /// In en, this message translates to:
  /// **'Store'**
  String get remoteViewStore;

  /// Quick-jump chip label on Remote for opening the Settings view on desktop Caskade.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get remoteViewSettings;

  /// Formatted playtime string shown when a game has zero recorded playtime.
  ///
  /// In en, this message translates to:
  /// **'Never played'**
  String get playtimeNeverPlayed;

  /// Formatted playtime string for a session shorter than one minute.
  ///
  /// In en, this message translates to:
  /// **'< 1 min'**
  String get playtimeUnderOneMinute;

  /// Formatted playtime in minutes when total duration is under one hour.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String playtimeMinutes(int minutes);

  /// Formatted playtime in whole hours.
  ///
  /// In en, this message translates to:
  /// **'{hours}h'**
  String playtimeHours(int hours);

  /// Formatted playtime in hours and minutes for durations under ten hours.
  ///
  /// In en, this message translates to:
  /// **'{hours}h {minutes}m'**
  String playtimeHoursMinutes(int hours, int minutes);

  /// Compact zero playtime label used in per-source playtime breakdown rows.
  ///
  /// In en, this message translates to:
  /// **'0m'**
  String get playtimeZeroShort;

  /// Section heading for the active Caskade instance controls panel on Home.
  ///
  /// In en, this message translates to:
  /// **'Instance controls'**
  String get homeInstanceControlsHeading;

  /// Toggle label for switching the connected Caskade host between console mode and desktop mode.
  ///
  /// In en, this message translates to:
  /// **'Console mode'**
  String get homeConsoleModeTitle;

  /// Subtitle under Console mode toggle when console mode is enabled.
  ///
  /// In en, this message translates to:
  /// **'Fullscreen pad layout active on {instanceName}'**
  String homeConsoleModeActiveSubtitle(String instanceName);

  /// Subtitle under Console mode toggle when desktop window mode is active.
  ///
  /// In en, this message translates to:
  /// **'Desktop window layout active on {instanceName}'**
  String homeConsoleModeDesktopSubtitle(String instanceName);

  /// Toggle label for enabling ongoing notification or Live Activity session controls.
  ///
  /// In en, this message translates to:
  /// **'Active session controls'**
  String get homeActiveSessionControlsTitle;

  /// Warning subtitle shown when active session controls are enabled but OS notification permission is denied.
  ///
  /// In en, this message translates to:
  /// **'Notifications are turned off in system settings'**
  String get homeActiveSessionPermissionDenied;

  /// Description subtitle explaining what Active session controls do.
  ///
  /// In en, this message translates to:
  /// **'Show an ongoing notification while a game is running'**
  String get homeActiveSessionSubtitle;

  /// Button label on Home to jump directly to the Remote tab.
  ///
  /// In en, this message translates to:
  /// **'Open remote'**
  String get homeOpenRemote;

  /// Title Case shelf heading on Home showing recently played games.
  ///
  /// In en, this message translates to:
  /// **'Recently Played'**
  String get homeRecentlyPlayedShelf;

  /// Compact badge next to the instance name when running in offline demo preview mode.
  ///
  /// In en, this message translates to:
  /// **'Demo'**
  String get homeDemoBadge;

  /// Subtitle beneath the connected instance name showing its operating system and active Caskade account.
  ///
  /// In en, this message translates to:
  /// **'{osLabel} · Signed in as {account}'**
  String homeSignedInSubtitle(String osLabel, String account);

  /// Progress text shown while waiting for a waking device to respond on the local network.
  ///
  /// In en, this message translates to:
  /// **'Waiting for {instanceName} to respond on LAN…'**
  String homeWaitingForLan(String instanceName);

  /// Home status while starting the companion with a cached library.
  ///
  /// In en, this message translates to:
  /// **'Connecting…'**
  String get homeConnecting;

  /// Home heading when the companion cannot load its initial device list.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t load your devices'**
  String get homeStartupFailure;

  /// Recovery step when the companion cannot load devices.
  ///
  /// In en, this message translates to:
  /// **'Check your network connection and try again.'**
  String get homeStartupHint;

  /// Shown when the phone has no network connection.
  ///
  /// In en, this message translates to:
  /// **'Connect to a network. Caskade will try again automatically.'**
  String get homeNoNetwork;

  /// Recovery steps when the active paired device cannot be reached.
  ///
  /// In en, this message translates to:
  /// **'Check that {instanceName} is awake, connected to the network and running Caskade.'**
  String homeOfflineHint(String instanceName);

  /// Uppercase HUD eyebrow label on the Home hero card while a game is starting.
  ///
  /// In en, this message translates to:
  /// **'STARTING'**
  String get homeEyebrowStarting;

  /// Uppercase HUD eyebrow label on the Home hero card while a game is stopping.
  ///
  /// In en, this message translates to:
  /// **'STOPPING'**
  String get homeEyebrowStopping;

  /// Uppercase HUD eyebrow label on the Home hero card when a game is running.
  ///
  /// In en, this message translates to:
  /// **'NOW PLAYING'**
  String get homeEyebrowNowPlaying;

  /// Uppercase HUD eyebrow label on the Home hero card when offering the most recent game to resume.
  ///
  /// In en, this message translates to:
  /// **'CONTINUE PLAYING'**
  String get homeEyebrowContinuePlaying;

  /// Primary hero button label when a game is running to open the Remote controller.
  ///
  /// In en, this message translates to:
  /// **'Control on TV'**
  String get homeControlOnTv;

  /// Primary Play button label naming the connected Caskade host.
  ///
  /// In en, this message translates to:
  /// **'Play on {instanceName}'**
  String homePlayOnInstance(String instanceName);

  /// Empty-state headline on Home when no Caskade devices are paired yet.
  ///
  /// In en, this message translates to:
  /// **'Pair with your Caskade PC'**
  String get homeEmptyTitle;

  /// Empty-state explanation on Home when no Caskade devices are paired yet.
  ///
  /// In en, this message translates to:
  /// **'Connect directly over your home network to browse your library, launch games, and drive console mode from your phone.'**
  String get homeEmptyBody;

  /// Primary empty-state CTA button on Home taking the user to the Devices tab.
  ///
  /// In en, this message translates to:
  /// **'Pair a device'**
  String get homePairDeviceButton;

  /// Placeholder text in the Library search bar.
  ///
  /// In en, this message translates to:
  /// **'Search games, platforms, or genres'**
  String get librarySearchHint;

  /// Tooltip on the Library sort menu button.
  ///
  /// In en, this message translates to:
  /// **'Sort library'**
  String get librarySortTooltip;

  /// Status text shown while a background library sync is running.
  ///
  /// In en, this message translates to:
  /// **'Syncing library…'**
  String get librarySyncingLabel;

  /// Status text showing incremental progress while syncing a large library.
  ///
  /// In en, this message translates to:
  /// **'Syncing library… {synced} / {total}'**
  String librarySyncingProgress(String synced, String total);

  /// Status strip label shown when browsing the cached local library snapshot offline.
  ///
  /// In en, this message translates to:
  /// **'Offline snapshot'**
  String get libraryOfflineSnapshot;

  /// Compact badge text when exactly one game is in the local cache.
  ///
  /// In en, this message translates to:
  /// **'1 cached'**
  String get libraryCachedSingle;

  /// Compact badge text showing the total number of cached games.
  ///
  /// In en, this message translates to:
  /// **'{count} cached'**
  String libraryCachedCount(String count);

  /// Compact badge text showing visible matches out of total cached games.
  ///
  /// In en, this message translates to:
  /// **'{visible} / {cached} cached'**
  String libraryCachedFilteredCount(String visible, String cached);

  /// Empty-state message shown when the current Library search or filter returns zero games.
  ///
  /// In en, this message translates to:
  /// **'No games match that filter.'**
  String get libraryNoMatchingGames;

  /// Uppercase HUD header above the tablet inline Quick Look side panel.
  ///
  /// In en, this message translates to:
  /// **'QUICK LOOK'**
  String get libraryQuickLookHeader;

  /// Tooltip on the expand button in the Quick Look side panel header.
  ///
  /// In en, this message translates to:
  /// **'Open full page'**
  String get libraryQuickLookOpenFullPageTooltip;

  /// Tooltip on the close button in the Quick Look side panel header.
  ///
  /// In en, this message translates to:
  /// **'Close quick look'**
  String get libraryQuickLookCloseTooltip;

  /// Empty-state heading inside the tablet Quick Look panel before a game is selected.
  ///
  /// In en, this message translates to:
  /// **'Quick look'**
  String get libraryQuickLookTitle;

  /// Empty-state instruction inside the tablet Quick Look panel before a game is selected.
  ///
  /// In en, this message translates to:
  /// **'Select a game to inspect details, releases, and playtime.'**
  String get libraryQuickLookEmptyBody;

  /// Fallback app bar title on the game detail screen if the game summary is not loaded.
  ///
  /// In en, this message translates to:
  /// **'Game details'**
  String get gameDetailTitleFallback;

  /// Message shown when the requested game cannot be found in cache or on the host.
  ///
  /// In en, this message translates to:
  /// **'Game details are unavailable.'**
  String get gameDetailUnavailable;

  /// Caption below Play showing which release will be launched when multiple releases exist.
  ///
  /// In en, this message translates to:
  /// **'Launch target: {releaseLabel}'**
  String gameDetailLaunchTarget(String releaseLabel);

  /// Notice banner on Game Detail when the paired instance is offline and only cached summary info is shown.
  ///
  /// In en, this message translates to:
  /// **'{instanceName} is offline. Showing cached summary details.'**
  String gameDetailOfflineFallback(String instanceName);

  /// Notice banner on Game Detail when full host details are unavailable and cached summary info is shown.
  ///
  /// In en, this message translates to:
  /// **'Showing cached summary details.'**
  String get gameDetailCachedFallback;

  /// Uppercase HUD section heading when a game has multiple selectable releases.
  ///
  /// In en, this message translates to:
  /// **'RELEASES'**
  String get gameDetailReleasesHeading;

  /// Uppercase HUD section heading when a game has a single install or release entry.
  ///
  /// In en, this message translates to:
  /// **'INSTALL & LAUNCH'**
  String get gameDetailInstallLaunchHeading;

  /// Compact badge showing how many release entries a game has.
  ///
  /// In en, this message translates to:
  /// **'{count} entries'**
  String gameDetailReleasesCount(int count);

  /// Instruction above the release picker radio list on the Game Detail page.
  ///
  /// In en, this message translates to:
  /// **'Choose which release to launch on {instanceName}.'**
  String gameDetailChooseReleasePrompt(String instanceName);

  /// Badge marking the user's preferred release for launching a game.
  ///
  /// In en, this message translates to:
  /// **'Preferred'**
  String get gameDetailPreferredBadge;

  /// Uppercase HUD section heading for a game's synopsis and tags.
  ///
  /// In en, this message translates to:
  /// **'ABOUT'**
  String get gameDetailAboutHeading;

  /// Uppercase HUD section heading for a game's playtime breakdown.
  ///
  /// In en, this message translates to:
  /// **'PLAYTIME'**
  String get gameDetailPlaytimeHeading;

  /// Empty-state text inside the Playtime panel when a game has zero recorded playtime.
  ///
  /// In en, this message translates to:
  /// **'No playtime recorded yet.'**
  String get gameDetailNoPlaytimeYet;

  /// Fallback playtime sentence when per-source breakdown is unavailable.
  ///
  /// In en, this message translates to:
  /// **'Total recorded playtime: {duration}.'**
  String gameDetailTotalPlaytime(String duration);

  /// Sub-heading above the list of recent play sessions on Game Detail.
  ///
  /// In en, this message translates to:
  /// **'Recent sessions'**
  String get gameDetailRecentSessionsHeading;

  /// Uppercase HUD section heading for the read-only saves and achievements panel.
  ///
  /// In en, this message translates to:
  /// **'SAVES & ACHIEVEMENTS'**
  String get gameDetailSavesAchievementsHeading;

  /// Badge indicating that saves and achievements are read-only in the companion app.
  ///
  /// In en, this message translates to:
  /// **'Read-only'**
  String get gameDetailReadOnlyBadge;

  /// Sub-section heading for game save sync status.
  ///
  /// In en, this message translates to:
  /// **'Saves'**
  String get gameDetailSavesHeading;

  /// Empty-state text shown for Saves when offline and no save summary is cached.
  ///
  /// In en, this message translates to:
  /// **'Connect to your Caskade PC to view save sync status.'**
  String get gameDetailSavesOfflinePrompt;

  /// Empty-state text shown for Saves when the host has no save sync metadata for this game.
  ///
  /// In en, this message translates to:
  /// **'No save sync metadata cached for this game.'**
  String get gameDetailSavesEmpty;

  /// Pluralised badge showing how many save slots are tracked for a game.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 save slot} other{{count} save slots}}'**
  String gameDetailSaveSlotCount(int count);

  /// Label stating when saves were last synced, paired with a relative time string.
  ///
  /// In en, this message translates to:
  /// **'Synced {relativeTime}'**
  String gameDetailSyncedRelative(String relativeTime);

  /// Label shown when a game's saves have not been synced yet.
  ///
  /// In en, this message translates to:
  /// **'Not synced yet'**
  String get gameDetailNotSyncedYet;

  /// Default explanatory note under Saves clarifying that saves are managed on desktop Caskade.
  ///
  /// In en, this message translates to:
  /// **'Read-only overview from your paired Caskade host. Manage saves on desktop.'**
  String get gameDetailSavesReadOnlyNote;

  /// Sub-section heading for game achievements summary.
  ///
  /// In en, this message translates to:
  /// **'Achievements'**
  String get gameDetailAchievementsHeading;

  /// Empty-state text shown for Achievements when offline and no achievement summary is cached.
  ///
  /// In en, this message translates to:
  /// **'Connect to your Caskade PC to view cached achievements.'**
  String get gameDetailAchievementsOfflinePrompt;

  /// Empty-state text shown for Achievements when no cached achievement summary exists.
  ///
  /// In en, this message translates to:
  /// **'No cached achievement summary for this game.'**
  String get gameDetailAchievementsEmpty;

  /// Progress text showing unlocked achievements out of total and percentage.
  ///
  /// In en, this message translates to:
  /// **'{unlocked} / {total} unlocked ({percentage}%)'**
  String gameDetailAchievementsUnlocked(
    int unlocked,
    int total,
    int percentage,
  );

  /// Sub-heading above the chips listing recently unlocked achievements.
  ///
  /// In en, this message translates to:
  /// **'Recently unlocked'**
  String get gameDetailRecentlyUnlockedHeading;

  /// Relative date label for a session played today.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get relativeDateToday;

  /// Relative date label for a session played yesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get relativeDateYesterday;

  /// Relative date label for a session played between 2 and 13 days ago.
  ///
  /// In en, this message translates to:
  /// **'{days} days ago'**
  String relativeDateDaysAgo(int days);

  /// Short calendar date for play sessions older than two weeks.
  ///
  /// In en, this message translates to:
  /// **'{day} {month, select, jan{Jan} feb{Feb} mar{Mar} apr{Apr} may{May} jun{Jun} jul{Jul} aug{Aug} sep{Sep} oct{Oct} nov{Nov} other{Dec}} {year}'**
  String relativeDateFull(int day, String month, int year);

  /// Relative time fragment used inside 'Synced just now'.
  ///
  /// In en, this message translates to:
  /// **'just now'**
  String get relativeTimeJustNow;

  /// Relative time fragment in minutes used inside 'Synced {relativeTime}'.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min ago'**
  String relativeTimeMinutesAgo(int minutes);

  /// Relative time fragment in hours used inside 'Synced {relativeTime}'.
  ///
  /// In en, this message translates to:
  /// **'{hours}h ago'**
  String relativeTimeHoursAgo(int hours);

  /// Lowercase relative time fragment used inside 'Synced yesterday'.
  ///
  /// In en, this message translates to:
  /// **'yesterday'**
  String get relativeTimeYesterday;

  /// Relative time fragment in days used inside 'Synced {relativeTime}'.
  ///
  /// In en, this message translates to:
  /// **'{days} days ago'**
  String relativeTimeDaysAgo(int days);

  /// Status banner text on Remote and Keyboard sheet when no Caskade instance is paired.
  ///
  /// In en, this message translates to:
  /// **'No connected instance'**
  String get remoteNoConnectedInstance;

  /// Status banner text on Remote when connected and ready to control the active host.
  ///
  /// In en, this message translates to:
  /// **'Controlling {instanceName}'**
  String remoteControllingInstance(String instanceName);

  /// Status banner text on Remote and Keyboard sheet when the active paired host is offline.
  ///
  /// In en, this message translates to:
  /// **'{instanceName} is offline'**
  String remoteInstanceOffline(String instanceName);

  /// Status banner feedback confirming a pad action was sent to the active host.
  ///
  /// In en, this message translates to:
  /// **'{action} → {instanceName}'**
  String remoteActionOnInstance(String action, String instanceName);

  /// Status banner feedback confirming a quick-jump view was opened on the active host.
  ///
  /// In en, this message translates to:
  /// **'Opened {view} on {instanceName}'**
  String remoteOpenedViewOnInstance(String view, String instanceName);

  /// Status banner feedback when empty text submit was forwarded to the host.
  ///
  /// In en, this message translates to:
  /// **'Submitted on {instanceName}'**
  String remoteSubmittedOnInstance(String instanceName);

  /// Status banner feedback when text input was cleared on the host.
  ///
  /// In en, this message translates to:
  /// **'Cleared input → {instanceName}'**
  String remoteClearedInputOnInstance(String instanceName);

  /// Status banner feedback when text was submitted to the host.
  ///
  /// In en, this message translates to:
  /// **'Submitted \"{preview}\" → {instanceName}'**
  String remoteSubmittedPreviewOnInstance(String preview, String instanceName);

  /// Status banner feedback when instant-search text was forwarded to the host.
  ///
  /// In en, this message translates to:
  /// **'Typed \"{preview}\" → {instanceName}'**
  String remoteTypedPreviewOnInstance(String preview, String instanceName);

  /// Status banner feedback after switching the active host into fullscreen console mode.
  ///
  /// In en, this message translates to:
  /// **'Switched to console mode'**
  String get remoteSwitchedConsoleMode;

  /// Status banner feedback after switching the active host back into desktop window mode.
  ///
  /// In en, this message translates to:
  /// **'Switched to desktop mode'**
  String get remoteSwitchedDesktopMode;

  /// Caption and accessible label for the LT trigger button on Remote.
  ///
  /// In en, this message translates to:
  /// **'Page up'**
  String get remotePageUp;

  /// Caption and accessible label for the RT trigger button on Remote.
  ///
  /// In en, this message translates to:
  /// **'Page down'**
  String get remotePageDown;

  /// Accessible label for the LB bumper button on Remote.
  ///
  /// In en, this message translates to:
  /// **'Previous tab'**
  String get remotePreviousTab;

  /// Accessible label for the RB bumper button on Remote.
  ///
  /// In en, this message translates to:
  /// **'Next tab'**
  String get remoteNextTab;

  /// Accessible label for the D-pad Up button on Remote.
  ///
  /// In en, this message translates to:
  /// **'Navigate up'**
  String get remoteNavigateUp;

  /// Accessible label for the D-pad Down button on Remote.
  ///
  /// In en, this message translates to:
  /// **'Navigate down'**
  String get remoteNavigateDown;

  /// Accessible label for the D-pad Left button on Remote.
  ///
  /// In en, this message translates to:
  /// **'Navigate left'**
  String get remoteNavigateLeft;

  /// Accessible label for the D-pad Right button on Remote.
  ///
  /// In en, this message translates to:
  /// **'Navigate right'**
  String get remoteNavigateRight;

  /// Caption and accessible label for the A primary button on Remote.
  ///
  /// In en, this message translates to:
  /// **'Select'**
  String get remoteSelect;

  /// Label and accessible label for the B button on Remote.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get remoteBack;

  /// Label and accessible label for the X button on Remote.
  ///
  /// In en, this message translates to:
  /// **'Quick look'**
  String get remoteQuickLook;

  /// Label and accessible label for the Y button on Remote.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get remoteSearch;

  /// Label and accessible label for the View system button on Remote.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get remoteView;

  /// Label and accessible label for the Menu system button on Remote.
  ///
  /// In en, this message translates to:
  /// **'Menu'**
  String get remoteMenu;

  /// Button label for the Guide button on Remote.
  ///
  /// In en, this message translates to:
  /// **'Guide'**
  String get remoteGuide;

  /// Button label with ellipsis on Remote that opens the mobile keyboard entry sheet.
  ///
  /// In en, this message translates to:
  /// **'Keyboard…'**
  String get remoteKeyboardButton;

  /// Accessible label without ellipsis for the Keyboard button on Remote.
  ///
  /// In en, this message translates to:
  /// **'Keyboard'**
  String get remoteKeyboardSemantics;

  /// Title of the keyboard entry sheet when opened from the Y Search action.
  ///
  /// In en, this message translates to:
  /// **'Search {targetName}'**
  String keyboardSearchTitle(String targetName);

  /// Title of the keyboard entry sheet when opened directly from the Keyboard button.
  ///
  /// In en, this message translates to:
  /// **'Keyboard for {targetName}'**
  String keyboardForTitle(String targetName);

  /// Helper text in the keyboard sheet when instant search forwarding is enabled.
  ///
  /// In en, this message translates to:
  /// **'Instant search filters as you type.'**
  String get keyboardInstantSearchHint;

  /// Helper text in the keyboard sheet when instant search forwarding is turned off.
  ///
  /// In en, this message translates to:
  /// **'Tap Send to forward text to {targetName}.'**
  String keyboardSendHint(String targetName);

  /// Input placeholder inside the keyboard sheet when opened for search.
  ///
  /// In en, this message translates to:
  /// **'Type a game title…'**
  String get keyboardSearchFieldHint;

  /// Input placeholder inside the keyboard sheet for general text entry.
  ///
  /// In en, this message translates to:
  /// **'Type text for {targetName}…'**
  String keyboardTextFieldHint(String targetName);

  /// Remaining UTF-8 byte counter shown as the user approaches the 512-byte text entry limit.
  ///
  /// In en, this message translates to:
  /// **'{count} bytes remaining'**
  String keyboardBytesRemaining(int count);

  /// Toggle chip label in the keyboard sheet enabling live debounced search forwarding.
  ///
  /// In en, this message translates to:
  /// **'Instant search'**
  String get keyboardInstantSearchLabel;

  /// Section heading on the Devices screen above paired Caskade computers.
  ///
  /// In en, this message translates to:
  /// **'Paired devices'**
  String get devicesPairedHeading;

  /// Button label with ellipsis opening the QR code scanner sheet.
  ///
  /// In en, this message translates to:
  /// **'Scan QR code…'**
  String get devicesScanQrButton;

  /// Button label with ellipsis opening the paste-pairing-link dialog.
  ///
  /// In en, this message translates to:
  /// **'Pair with link…'**
  String get devicesPairWithLinkButton;

  /// Empty-state text in Paired devices when no Caskade computer is paired.
  ///
  /// In en, this message translates to:
  /// **'No paired devices yet. Pair with a nearby Caskade computer below, scan a QR code, or paste a pairing link.'**
  String get devicesNoPairedEmpty;

  /// Section heading on Devices above mDNS-discovered nearby Caskade computers.
  ///
  /// In en, this message translates to:
  /// **'Nearby on your network'**
  String get devicesNearbyHeading;

  /// Subtitle explaining how nearby Caskade instances are discovered and verified.
  ///
  /// In en, this message translates to:
  /// **'Found automatically over local mDNS. Both devices show a 6-digit code to confirm.'**
  String get devicesNearbyDescription;

  /// Empty-state text shown while scanning the LAN for unpaired Caskade instances.
  ///
  /// In en, this message translates to:
  /// **'Looking for nearby Caskade instances…'**
  String get devicesLookingForNearby;

  /// Section heading on Devices above the About Caskade Companion entry.
  ///
  /// In en, this message translates to:
  /// **'About & legal'**
  String get devicesAboutLegalHeading;

  /// Row title on Devices that opens the About screen.
  ///
  /// In en, this message translates to:
  /// **'About Caskade Companion'**
  String get devicesAboutTileTitle;

  /// Row subtitle under About Caskade Companion.
  ///
  /// In en, this message translates to:
  /// **'Version, privacy policy, and open-source licences'**
  String get devicesAboutTileSubtitle;

  /// Confirmation dialog title when forgetting a paired Caskade device.
  ///
  /// In en, this message translates to:
  /// **'Forget {deviceName}?'**
  String devicesForgetDialogTitle(String deviceName);

  /// Confirmation dialog explanation clarifying that Forget ends pairing without deleting data.
  ///
  /// In en, this message translates to:
  /// **'This ends the pairing with {deviceName}. Nothing on either device is deleted, and you can pair again later.'**
  String devicesForgetDialogBody(String deviceName);

  /// Status line on a paired device card showing which game is running on that host.
  ///
  /// In en, this message translates to:
  /// **'Playing {gameTitle}'**
  String devicesPlayingGame(String gameTitle);

  /// Button label on an inactive paired device card to make it the active controlled device.
  ///
  /// In en, this message translates to:
  /// **'Control'**
  String get devicesControlButton;

  /// Badge label on the currently selected paired device card.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get devicesActiveBadge;

  /// Heading in the 6-digit code pairing sheet.
  ///
  /// In en, this message translates to:
  /// **'Pair with {deviceName}'**
  String pairingCodeTitle(String deviceName);

  /// Instruction in the 6-digit code pairing sheet asking the user to compare verification codes.
  ///
  /// In en, this message translates to:
  /// **'Check that {deviceName} ({osLabel}) shows the same 6-digit code before confirming.'**
  String pairingCodeInstructions(String deviceName, String osLabel);

  /// Primary confirmation button in the 6-digit code pairing sheet.
  ///
  /// In en, this message translates to:
  /// **'Codes match'**
  String get pairingCodesMatch;

  /// Dialog title for pasting a single-use pairing link.
  ///
  /// In en, this message translates to:
  /// **'Pair with link'**
  String get pairingLinkDialogTitle;

  /// Instruction telling the user where to copy a pairing link in desktop Caskade.
  ///
  /// In en, this message translates to:
  /// **'Paste a single-use pairing link from Settings → Devices in Caskade.'**
  String get pairingLinkDialogDescription;

  /// Monospace placeholder showing the expected pairing link format.
  ///
  /// In en, this message translates to:
  /// **'caskade://pair?t=caskadepair…'**
  String get pairingLinkFieldHint;

  /// Dialog title shown when an incoming deep link or scanned QR link cannot be parsed as a pairing link.
  ///
  /// In en, this message translates to:
  /// **'Invalid pairing link'**
  String get pairingInvalidLinkTitle;

  /// Default explanation shown when a pairing link is malformed.
  ///
  /// In en, this message translates to:
  /// **'That link does not look like a Caskade pairing link. Check that you copied the whole link.'**
  String get pairingInvalidLinkDefaultMessage;

  /// Fallback target name used in pairing confirmation dialogs when neither device name nor peer ID is known.
  ///
  /// In en, this message translates to:
  /// **'Caskade computer'**
  String get pairingFallbackTarget;

  /// Confirmation dialog title before accepting a deep link or scanned QR pairing link.
  ///
  /// In en, this message translates to:
  /// **'Pair with {target}?'**
  String pairingConfirmTitle(String target);

  /// Confirmation dialog body when the pairing link arrived via an OS deep link.
  ///
  /// In en, this message translates to:
  /// **'You opened a Caskade pairing link for {target}. Confirm to pair this device and allow library sync and remote control.'**
  String pairingConfirmDeepLinkBody(String target);

  /// Confirmation dialog body when the pairing link came from scanning a QR code.
  ///
  /// In en, this message translates to:
  /// **'You scanned a Caskade pairing QR code for {target}. Confirm to pair this device and allow library sync and remote control.'**
  String pairingConfirmQrBody(String target);

  /// Uppercase HUD label above the shortened iroh peer endpoint ID in the pairing confirmation dialog.
  ///
  /// In en, this message translates to:
  /// **'PEER ID'**
  String get pairingPeerIdLabel;

  /// Title of the QR code scanner bottom sheet.
  ///
  /// In en, this message translates to:
  /// **'Scan pairing QR code'**
  String get qrScannerTitle;

  /// Subtitle explaining where to find the pairing QR code on desktop Caskade.
  ///
  /// In en, this message translates to:
  /// **'Point your camera at the QR code shown in Settings → Devices on your Caskade computer.'**
  String get qrScannerSubtitle;

  /// Inline warning shown if the user scans a QR code that is not a valid Caskade pairing link.
  ///
  /// In en, this message translates to:
  /// **'That QR code is not a Caskade pairing code. Point the camera at the QR code shown in Settings → Devices.'**
  String get qrScannerNotCaskadeNotice;

  /// Fallback button label with ellipsis in the QR scanner sheet to paste a pairing link manually.
  ///
  /// In en, this message translates to:
  /// **'Paste link instead…'**
  String get qrScannerPasteInstead;

  /// Loading label shown while checking runtime camera permission.
  ///
  /// In en, this message translates to:
  /// **'Checking camera access…'**
  String get qrScannerCheckingCamera;

  /// Status badge shown when camera permission was denied and can be requested again.
  ///
  /// In en, this message translates to:
  /// **'Permission needed'**
  String get qrScannerPermissionNeededBadge;

  /// Heading shown when camera permission is denied.
  ///
  /// In en, this message translates to:
  /// **'Camera permission needed'**
  String get qrScannerPermissionNeededTitle;

  /// Explanation reassuring the user that QR camera scanning stays strictly on-device.
  ///
  /// In en, this message translates to:
  /// **'Allow camera access to scan a pairing QR code. Camera frames stay on this device and are never saved or sent anywhere.'**
  String get qrScannerPermissionNeededBody;

  /// Status badge shown when camera access is permanently denied in system settings.
  ///
  /// In en, this message translates to:
  /// **'Camera blocked'**
  String get qrScannerBlockedBadge;

  /// Heading shown when camera access is permanently denied.
  ///
  /// In en, this message translates to:
  /// **'Camera access is turned off'**
  String get qrScannerBlockedTitle;

  /// Explanation directing the user to system settings or the manual paste-link fallback.
  ///
  /// In en, this message translates to:
  /// **'Caskade does not have permission to use the camera. Enable camera access in system settings, or paste the pairing link instead.'**
  String get qrScannerBlockedBody;

  /// Status badge shown when the device has no usable camera.
  ///
  /// In en, this message translates to:
  /// **'Unavailable'**
  String get qrScannerUnavailableBadge;

  /// Heading shown when no camera is available on the device.
  ///
  /// In en, this message translates to:
  /// **'Camera unavailable'**
  String get qrScannerUnavailableTitle;

  /// Explanation suggesting pasting the pairing link when no camera is available.
  ///
  /// In en, this message translates to:
  /// **'No camera is available on this device right now. Copy the pairing link from Caskade and paste it instead.'**
  String get qrScannerUnavailableBody;

  /// Status badge displayed inside the active QR viewfinder when camera scanning is live.
  ///
  /// In en, this message translates to:
  /// **'Camera ready'**
  String get qrScannerCameraReady;

  /// Instruction displayed inside the active QR scanner viewfinder.
  ///
  /// In en, this message translates to:
  /// **'Align the QR code inside the frame'**
  String get qrScannerAlignHint;

  /// Accessible label for the live camera preview shown inside the QR scanner viewfinder while scanning.
  ///
  /// In en, this message translates to:
  /// **'Live camera view'**
  String get qrScannerLivePreviewSemantics;

  /// Confirmation dialog title before stopping a running game on the connected host.
  ///
  /// In en, this message translates to:
  /// **'Stop {gameTitle}?'**
  String stopGameDialogTitle(String gameTitle);

  /// Confirmation dialog body warning about unsaved progress before stopping a game.
  ///
  /// In en, this message translates to:
  /// **'This ends {gameTitle} on {instanceName}. Unsaved progress may be lost.'**
  String stopGameDialogBody(String gameTitle, String instanceName);

  /// Cancel button label in the stop-game confirmation dialog.
  ///
  /// In en, this message translates to:
  /// **'Keep playing'**
  String get stopGameKeepPlaying;

  /// Dialog title when the companion's device identity key is missing from OS secure storage.
  ///
  /// In en, this message translates to:
  /// **'Device identity missing'**
  String get identityRecoveryMissingTitle;

  /// Dialog title when the companion's device identity key cannot be read or is corrupted.
  ///
  /// In en, this message translates to:
  /// **'Device identity unavailable'**
  String get identityRecoveryUnavailableTitle;

  /// Warning badge inside the identity recovery dialog indicating existing pairings will need to be re-established.
  ///
  /// In en, this message translates to:
  /// **'Re-pairing required'**
  String get identityRecoveryRepairingBadge;

  /// Explanation in the identity recovery dialog describing the consequence of regenerating the key.
  ///
  /// In en, this message translates to:
  /// **'Your device identity could not be read. Regenerating it creates a new identity and requires re-pairing your Caskade PCs.'**
  String get identityRecoveryBody;

  /// Destructive confirmation button to generate a new device identity.
  ///
  /// In en, this message translates to:
  /// **'Regenerate identity'**
  String get identityRecoveryConfirmButton;

  /// Headline on the launch wait banner when the host may be waiting for on-screen confirmation.
  ///
  /// In en, this message translates to:
  /// **'Waiting for {instanceName}'**
  String launchWaitAwaitingHeadline(String instanceName);

  /// Headline on the launch wait banner right after a launch request is sent.
  ///
  /// In en, this message translates to:
  /// **'Starting {gameTitle}…'**
  String launchWaitStartingHeadline(String gameTitle);

  /// Detail text on the launch wait banner when the host is taking longer and may show an interactive prompt.
  ///
  /// In en, this message translates to:
  /// **'Check the screen on {instanceName} — Caskade may be asking for an admin PIN, launch choice, or save conflict confirmation.'**
  String launchWaitAwaitingDetail(String instanceName);

  /// Initial detail text on the launch wait banner while waiting for the host to start the game.
  ///
  /// In en, this message translates to:
  /// **'Waiting for {instanceName} — check the screen if Caskade is asking for an admin PIN, launch choice, or save conflict.'**
  String launchWaitStartingDetail(String instanceName);

  /// Header title of the Appearance customisation sheet.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearanceTitle;

  /// Section heading for selecting a built-in Caskade theme preset.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get appearanceThemeHeading;

  /// Subtitle under the Theme heading in Appearance.
  ///
  /// In en, this message translates to:
  /// **'Built-in Caskade palettes matched to the desktop app.'**
  String get appearanceThemeSubtitle;

  /// Description of the built-in Nexus theme preset.
  ///
  /// In en, this message translates to:
  /// **'Indigo and cyan accents, glass panels, HUD frames, and a faint grid.'**
  String get appearanceThemeNexusDescription;

  /// Description of the built-in Cobalt theme preset.
  ///
  /// In en, this message translates to:
  /// **'Deep cobalt and clean white with pill controls and soft rounded panels.'**
  String get appearanceThemeCobaltDescription;

  /// Description of the built-in Emerald theme preset.
  ///
  /// In en, this message translates to:
  /// **'Near-black and vivid emerald with crisp square tiles and bold accents.'**
  String get appearanceThemeEmeraldDescription;

  /// Description of the built-in Engage light theme preset.
  ///
  /// In en, this message translates to:
  /// **'Bright white and pale grey with playful red and teal accents.'**
  String get appearanceThemeEngageDescription;

  /// Accessible label for a theme preset card.
  ///
  /// In en, this message translates to:
  /// **'{themeName} theme'**
  String appearanceThemeSemantics(String themeName);

  /// Brightness badge label on light theme presets.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get appearanceToneLight;

  /// Brightness badge label on dark theme presets.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get appearanceToneDark;

  /// Section heading for selecting a custom accent colour in Appearance.
  ///
  /// In en, this message translates to:
  /// **'Accent colour'**
  String get appearanceAccentHeading;

  /// WCAG contrast ratio pill next to Accent colour.
  ///
  /// In en, this message translates to:
  /// **'{ratio}:1 contrast'**
  String appearanceAccentContrastBadge(String ratio);

  /// Subtitle explaining automatic WCAG contrast protection for accent colours.
  ///
  /// In en, this message translates to:
  /// **'Accents keep at least 3:1 contrast against surfaces.'**
  String get appearanceAccentSubtitle;

  /// Chip label to revert the accent colour to the selected theme's default.
  ///
  /// In en, this message translates to:
  /// **'Theme default'**
  String get appearanceAccentThemeDefault;

  /// Accessible label for an accent colour swatch circle.
  ///
  /// In en, this message translates to:
  /// **'{swatchName} accent colour'**
  String appearanceAccentSwatchSemantics(String swatchName);

  /// Notice shown when a custom accent colour was lightened or darkened to satisfy >= 3:1 contrast.
  ///
  /// In en, this message translates to:
  /// **'Adjusted slightly to maintain >= 3:1 readability on {themeName}.'**
  String appearanceAccentAdjustedNote(String themeName);

  /// Name of the Indigo accent colour swatch.
  ///
  /// In en, this message translates to:
  /// **'Indigo'**
  String get swatchIndigo;

  /// Name of the Cyan accent colour swatch.
  ///
  /// In en, this message translates to:
  /// **'Cyan'**
  String get swatchCyan;

  /// Name of the Emerald accent colour swatch.
  ///
  /// In en, this message translates to:
  /// **'Emerald'**
  String get swatchEmerald;

  /// Name of the Crimson accent colour swatch.
  ///
  /// In en, this message translates to:
  /// **'Crimson'**
  String get swatchCrimson;

  /// Name of the Amber accent colour swatch.
  ///
  /// In en, this message translates to:
  /// **'Amber'**
  String get swatchAmber;

  /// Name of the Violet accent colour swatch.
  ///
  /// In en, this message translates to:
  /// **'Violet'**
  String get swatchViolet;

  /// Name of the Rose accent colour swatch.
  ///
  /// In en, this message translates to:
  /// **'Rose'**
  String get swatchRose;

  /// Name of the Teal accent colour swatch.
  ///
  /// In en, this message translates to:
  /// **'Teal'**
  String get swatchTeal;

  /// Section heading for density and visual effects toggles in Appearance.
  ///
  /// In en, this message translates to:
  /// **'Layout & effects'**
  String get appearanceLayoutEffectsHeading;

  /// Switch label enabling compact interface spacing.
  ///
  /// In en, this message translates to:
  /// **'Compact density'**
  String get appearanceCompactDensityTitle;

  /// Switch subtitle explaining Compact density.
  ///
  /// In en, this message translates to:
  /// **'Tighter spacing and card padding to show more at once'**
  String get appearanceCompactDensitySubtitle;

  /// Switch label turning off decorative grid, glow, and HUD frame effects.
  ///
  /// In en, this message translates to:
  /// **'Reduced effects'**
  String get appearanceReducedEffectsTitle;

  /// Switch subtitle explaining Reduced effects.
  ///
  /// In en, this message translates to:
  /// **'Turns off backdrop grid, glow washes, and HUD corner frames'**
  String get appearanceReducedEffectsSubtitle;

  /// Section heading in Appearance for choosing the in-app display language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get appearanceLanguageHeading;

  /// Subtitle under Language explaining that switching languages takes effect without restarting.
  ///
  /// In en, this message translates to:
  /// **'Changes update every screen immediately.'**
  String get appearanceLanguageSubtitle;

  /// Language option following the operating system locale.
  ///
  /// In en, this message translates to:
  /// **'System default'**
  String get appearanceLanguageSystemDefault;

  /// Language autonym option for British English.
  ///
  /// In en, this message translates to:
  /// **'English (UK)'**
  String get appearanceLanguageEnglishUk;

  /// Language autonym option for Swedish.
  ///
  /// In en, this message translates to:
  /// **'Svenska'**
  String get appearanceLanguageSwedish;

  /// Section heading for developer demo preview mode toggle in Appearance.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get appearancePreviewHeading;

  /// Switch label toggling offline demo household fixtures.
  ///
  /// In en, this message translates to:
  /// **'Demo preview mode'**
  String get appearanceDemoModeTitle;

  /// Switch subtitle explaining Demo preview mode.
  ///
  /// In en, this message translates to:
  /// **'Use sample household devices instead of live connections'**
  String get appearanceDemoModeSubtitle;

  /// App bar title of the About screen.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get aboutTitle;

  /// Error message shown on the About screen if the bundled notices JSON fails to load.
  ///
  /// In en, this message translates to:
  /// **'Unable to load legal notices: {error}'**
  String aboutLoadError(String error);

  /// Short tagline shown beneath the app name on the About screen.
  ///
  /// In en, this message translates to:
  /// **'Local-first companion for your Caskade library'**
  String get aboutTagline;

  /// App version string when no build number is present.
  ///
  /// In en, this message translates to:
  /// **'Version {version}'**
  String aboutVersionOnly(String version);

  /// App version string including build number.
  ///
  /// In en, this message translates to:
  /// **'Version {version} (build {buildNumber})'**
  String aboutVersionWithBuild(String version, String buildNumber);

  /// Status pill on About highlighting zero telemetry.
  ///
  /// In en, this message translates to:
  /// **'No telemetry'**
  String get aboutNoTelemetryBadge;

  /// Label pairing an SPDX identifier such as MIT with the word licence.
  ///
  /// In en, this message translates to:
  /// **'{licence} licence'**
  String aboutSpdxLicenceLabel(String licence);

  /// Heading of the Privacy policy card and modal sheet on About.
  ///
  /// In en, this message translates to:
  /// **'Privacy policy'**
  String get aboutPrivacyPolicyHeading;

  /// Fallback subtitle in the Privacy policy sheet when no repository URL is set.
  ///
  /// In en, this message translates to:
  /// **'Zero telemetry · Zero cloud'**
  String get aboutPrivacyPolicySubtitleFallback;

  /// Plain-English privacy summary displayed on the About screen.
  ///
  /// In en, this message translates to:
  /// **'Caskade Companion collects no personal data, runs no analytics or crash trackers, and uses no cloud servers or accounts. It speaks directly with the Caskade computers you pair on your own network.'**
  String get aboutPrivacyPolicySummary;

  /// Button label with ellipsis opening the full offline privacy policy sheet.
  ///
  /// In en, this message translates to:
  /// **'Read full privacy policy…'**
  String get aboutReadFullPrivacyPolicy;

  /// Heading of the app licence card on About.
  ///
  /// In en, this message translates to:
  /// **'Licence'**
  String get aboutLicenceHeading;

  /// Sentence stating the app's open-source licence on the About screen.
  ///
  /// In en, this message translates to:
  /// **'{appName} is open-source software released under the {licence} licence.'**
  String aboutLicenceDescription(String appName, String licence);

  /// Button label with ellipsis opening the verbatim app licence text sheet.
  ///
  /// In en, this message translates to:
  /// **'View {licence} licence…'**
  String aboutViewSpdxLicence(String licence);

  /// Section heading above the searchable third-party open-source notices list.
  ///
  /// In en, this message translates to:
  /// **'Third-party licences'**
  String get aboutThirdPartyLicencesHeading;

  /// Counter showing how many third-party licence entries match the active search and ecosystem filter.
  ///
  /// In en, this message translates to:
  /// **'{filtered} of {total}'**
  String aboutLicencesCountOfTotal(int filtered, int total);

  /// Placeholder text in the third-party licences search field.
  ///
  /// In en, this message translates to:
  /// **'Search packages, crates, or licences'**
  String get aboutSearchLicencesHint;

  /// Ecosystem filter chip showing all third-party packages.
  ///
  /// In en, this message translates to:
  /// **'All ({count})'**
  String aboutFilterAll(int count);

  /// Ecosystem filter chip showing Flutter and Dart packages.
  ///
  /// In en, this message translates to:
  /// **'Flutter & Dart ({count})'**
  String aboutFilterDart(int count);

  /// Ecosystem filter chip showing Rust crates.
  ///
  /// In en, this message translates to:
  /// **'Rust ({count})'**
  String aboutFilterRust(int count);

  /// Ecosystem filter chip showing bundled font licences.
  ///
  /// In en, this message translates to:
  /// **'Fonts ({count})'**
  String aboutFilterFonts(int count);

  /// Ecosystem pill badge on a Dart package notice card.
  ///
  /// In en, this message translates to:
  /// **'Dart'**
  String get aboutBadgeDart;

  /// Ecosystem pill badge on a Rust crate notice card.
  ///
  /// In en, this message translates to:
  /// **'Rust'**
  String get aboutBadgeRust;

  /// Ecosystem pill badge on a bundled font notice card.
  ///
  /// In en, this message translates to:
  /// **'Font'**
  String get aboutBadgeFont;

  /// Ecosystem pill badge on an uncategorised third-party notice card.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get aboutBadgeOther;

  /// Empty-state text when filtering to Fonts in a build with zero bundled font licences.
  ///
  /// In en, this message translates to:
  /// **'No bundled font licences are included in this build. Any bundled font families will appear here automatically.'**
  String get aboutNoBundledFonts;

  /// Empty-state text when a search or ecosystem filter matches no third-party licences.
  ///
  /// In en, this message translates to:
  /// **'No matching third-party licences.'**
  String get aboutNoMatchingLicences;

  /// Heading for section 1 of the offline privacy policy.
  ///
  /// In en, this message translates to:
  /// **'Zero telemetry, zero cloud'**
  String get privacySectionZeroTelemetryHeading;

  /// Body for section 1 of the offline privacy policy.
  ///
  /// In en, this message translates to:
  /// **'Caskade Companion does not collect, store, sell, or share any personal information, usage analytics, advertising identifiers, or diagnostic telemetry. There is no Caskade account and no central cloud service.'**
  String get privacySectionZeroTelemetryBody;

  /// Heading for section 2 of the offline privacy policy.
  ///
  /// In en, this message translates to:
  /// **'What stays on your device'**
  String get privacySectionLocalDataHeading;

  /// Body for section 2 of the offline privacy policy.
  ///
  /// In en, this message translates to:
  /// **'Your device identity key (ed25519) and per-device pairing grants are stored strictly inside your operating system keychain (iOS Keychain or Android Keystore). Paired device metadata and the library view fetched from your own Caskade computer stay local to your device.'**
  String get privacySectionLocalDataBody;

  /// Heading for section 3 of the offline privacy policy.
  ///
  /// In en, this message translates to:
  /// **'How devices communicate'**
  String get privacySectionCommunicationHeading;

  /// Body for section 3 of the offline privacy policy.
  ///
  /// In en, this message translates to:
  /// **'Caskade discovers nearby instances on your local network using mDNS (_caskade._udp) and connects over end-to-end encrypted iroh QUIC and TLS 1.3 streams (caskade/sync/1). If you opt in to remote relay routing on your host computer, only end-to-end encrypted traffic passes through the relay.'**
  String get privacySectionCommunicationBody;

  /// Heading for section 4 of the offline privacy policy.
  ///
  /// In en, this message translates to:
  /// **'Permissions'**
  String get privacySectionPermissionsHeading;

  /// Body for section 4 of the offline privacy policy.
  ///
  /// In en, this message translates to:
  /// **'Local network access is used solely to find and control your paired Caskade computers. When you scan a pairing QR code, camera frames are processed exclusively on-device to decode the pairing link and are never saved or transmitted.'**
  String get privacySectionPermissionsBody;

  /// Heading for section 5 of the offline privacy policy.
  ///
  /// In en, this message translates to:
  /// **'Removing your data'**
  String get privacySectionRemovingDataHeading;

  /// Body for section 5 of the offline privacy policy.
  ///
  /// In en, this message translates to:
  /// **'You can revoke a pairing at any time with Forget on the Devices screen. Uninstalling Caskade Companion removes all locally stored data and pairing credentials from your device.'**
  String get privacySectionRemovingDataBody;

  /// Accessible label for the active device chip in the main app bar combining device name, connection status, and action.
  ///
  /// In en, this message translates to:
  /// **'{instanceName}, {status}. Open Devices'**
  String appBarActiveInstanceSemantics(String instanceName, String status);

  /// Accessible label announced by screen readers for loading progress indicators.
  ///
  /// In en, this message translates to:
  /// **'Loading'**
  String get semanticsLoading;

  /// Accessible label announced by screen readers while confirming a pairing request.
  ///
  /// In en, this message translates to:
  /// **'Pairing'**
  String get semanticsPairingInProgress;

  /// Accessible label for the clickable connection status badge on the Home instance banner.
  ///
  /// In en, this message translates to:
  /// **'Connection status: {status}. Open Devices'**
  String homeConnectionStatusButtonSemantics(String status);

  /// Accessible label for a game's Play button so screen readers identify which game will launch.
  ///
  /// In en, this message translates to:
  /// **'Play {gameTitle}'**
  String semanticsPlayGame(String gameTitle);

  /// Accessible label without ellipsis for a game's Stop button so screen readers identify which game will stop.
  ///
  /// In en, this message translates to:
  /// **'Stop {gameTitle}'**
  String semanticsStopGame(String gameTitle);

  /// Accessible label without ellipsis for the Scan QR code button on Devices.
  ///
  /// In en, this message translates to:
  /// **'Scan QR code'**
  String get devicesScanQrSemantics;

  /// Accessible label without ellipsis for the Pair with link button on Devices.
  ///
  /// In en, this message translates to:
  /// **'Pair with link'**
  String get devicesPairWithLinkSemantics;

  /// Accessible label without ellipsis for a nearby device's Pair button.
  ///
  /// In en, this message translates to:
  /// **'Pair with {deviceName}'**
  String devicesPairDeviceSemantics(String deviceName);

  /// Accessible label without ellipsis for a paired device's Forget button.
  ///
  /// In en, this message translates to:
  /// **'Forget {deviceName}'**
  String devicesForgetDeviceSemantics(String deviceName);

  /// Accessible label for the Control button on an inactive paired device card.
  ///
  /// In en, this message translates to:
  /// **'Control {deviceName}'**
  String devicesControlDeviceSemantics(String deviceName);

  /// Accessible label for the Wake-on-LAN button on an offline paired device card.
  ///
  /// In en, this message translates to:
  /// **'Wake {deviceName}'**
  String devicesWakeDeviceSemantics(String deviceName);

  /// Accessible label for the Sync now button on a paired device card.
  ///
  /// In en, this message translates to:
  /// **'Sync {deviceName}'**
  String devicesSyncDeviceSemantics(String deviceName);

  /// Accessible label spelling out the 6-digit verification code digit by digit for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Verification code: {spacedDigits}'**
  String pairingCodeValueSemantics(String spacedDigits);

  /// Accessible label without ellipsis for the Paste link instead fallback button in the QR scanner sheet.
  ///
  /// In en, this message translates to:
  /// **'Paste link instead'**
  String get qrScannerPasteInsteadSemantics;

  /// Accessible label without ellipsis for the button opening the full privacy policy sheet.
  ///
  /// In en, this message translates to:
  /// **'Read full privacy policy'**
  String get aboutReadFullPrivacyPolicySemantics;

  /// Accessible label without ellipsis for the button opening the verbatim app licence sheet.
  ///
  /// In en, this message translates to:
  /// **'View {licence} licence'**
  String aboutViewSpdxLicenceSemantics(String licence);

  /// Button label with ellipsis opening the remote host power actions sheet.
  ///
  /// In en, this message translates to:
  /// **'Power…'**
  String get actionPowerPrompt;

  /// Primary confirmation button label for saving edited settings in a dialog.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get actionSave;

  /// Accessible label without ellipsis for the Power button on a connected host card.
  ///
  /// In en, this message translates to:
  /// **'Power options for {instanceName}'**
  String powerButtonSemantics(String instanceName);

  /// Heading of the modal sheet listing available remote host power actions.
  ///
  /// In en, this message translates to:
  /// **'Power options'**
  String get powerSheetTitle;

  /// Warning displayed in the power action sheet and confirmation dialog when a game is currently running on the host.
  ///
  /// In en, this message translates to:
  /// **'{gameTitle} is running. Unsaved progress may be lost.'**
  String powerRunningGameWarning(String gameTitle);

  /// Action label to put the connected host computer to sleep immediately.
  ///
  /// In en, this message translates to:
  /// **'Sleep'**
  String get powerActionSleep;

  /// Subtitle explaining the Sleep option inside the power action sheet.
  ///
  /// In en, this message translates to:
  /// **'Put {instanceName} to sleep'**
  String powerActionSleepSubtitle(String instanceName);

  /// Accessible label without ellipsis for the Sleep action in the power sheet.
  ///
  /// In en, this message translates to:
  /// **'Put {instanceName} to sleep'**
  String powerActionSleepSemantics(String instanceName);

  /// Confirmation button verb to restart the connected host computer.
  ///
  /// In en, this message translates to:
  /// **'Restart'**
  String get powerActionRestart;

  /// Action label with ellipsis opening the restart confirmation dialog.
  ///
  /// In en, this message translates to:
  /// **'Restart…'**
  String get powerActionRestartPrompt;

  /// Subtitle explaining the Restart option inside the power action sheet.
  ///
  /// In en, this message translates to:
  /// **'Restart {instanceName}'**
  String powerActionRestartSubtitle(String instanceName);

  /// Accessible label without ellipsis for the Restart action in the power sheet.
  ///
  /// In en, this message translates to:
  /// **'Restart {instanceName}'**
  String powerActionRestartSemantics(String instanceName);

  /// Confirmation button verb to shut down the connected host computer.
  ///
  /// In en, this message translates to:
  /// **'Shut down'**
  String get powerActionShutdown;

  /// Action label with ellipsis opening the shut down confirmation dialog.
  ///
  /// In en, this message translates to:
  /// **'Shut down…'**
  String get powerActionShutdownPrompt;

  /// Subtitle explaining the Shut down option inside the power action sheet.
  ///
  /// In en, this message translates to:
  /// **'Turn off {instanceName}'**
  String powerActionShutdownSubtitle(String instanceName);

  /// Accessible label without ellipsis for the Shut down action in the power sheet.
  ///
  /// In en, this message translates to:
  /// **'Shut down {instanceName}'**
  String powerActionShutdownSemantics(String instanceName);

  /// Title of the confirmation dialog before restarting a connected host computer.
  ///
  /// In en, this message translates to:
  /// **'Restart {instanceName}?'**
  String powerConfirmRestartTitle(String instanceName);

  /// Body explanation in the confirmation dialog before restarting a connected host computer.
  ///
  /// In en, this message translates to:
  /// **'Restart {instanceName} now? Your connection will drop until it starts up again.'**
  String powerConfirmRestartBody(String instanceName);

  /// Title of the confirmation dialog before shutting down a connected host computer.
  ///
  /// In en, this message translates to:
  /// **'Shut down {instanceName}?'**
  String powerConfirmShutdownTitle(String instanceName);

  /// Body explanation in the confirmation dialog before shutting down a connected host computer.
  ///
  /// In en, this message translates to:
  /// **'Shut down {instanceName} now? You can wake it later with Wake-on-LAN.'**
  String powerConfirmShutdownBody(String instanceName);

  /// Metadata line on a paired device card showing a Wake-on-LAN MAC address learned automatically from the host.
  ///
  /// In en, this message translates to:
  /// **'Wake-on-LAN: {macAddress} · Learned automatically'**
  String devicesWolMacAuto(String macAddress);

  /// Metadata line on a paired device card showing a manually overridden Wake-on-LAN MAC address.
  ///
  /// In en, this message translates to:
  /// **'Wake-on-LAN: {macAddress} · Manual'**
  String devicesWolMacManual(String macAddress);

  /// Metadata line on a paired device card showing a saved Wake-on-LAN MAC address.
  ///
  /// In en, this message translates to:
  /// **'Wake-on-LAN: {macAddress}'**
  String devicesWolMacSaved(String macAddress);

  /// Accessible label without ellipsis for the Wake MAC edit button on a paired device card.
  ///
  /// In en, this message translates to:
  /// **'Edit Wake-on-LAN MAC address for {deviceName}'**
  String devicesWakeMacButtonSemantics(String deviceName);

  /// Title of the dialog for viewing or overriding a device's Wake-on-LAN MAC address.
  ///
  /// In en, this message translates to:
  /// **'Wake-on-LAN address'**
  String get devicesWolDialogTitle;

  /// Description in the Wake-on-LAN MAC address dialog explaining automatic discovery and manual override.
  ///
  /// In en, this message translates to:
  /// **'Caskade learns the MAC address for {deviceName} automatically when connected. Enter an address below to override it.'**
  String devicesWolDialogBody(String deviceName);

  /// Input label for the Wake-on-LAN MAC address text field.
  ///
  /// In en, this message translates to:
  /// **'MAC address'**
  String get devicesWolDialogFieldLabel;

  /// Placeholder example MAC address shown in the Wake-on-LAN text field.
  ///
  /// In en, this message translates to:
  /// **'aa:bb:cc:dd:ee:ff'**
  String get devicesWolDialogFieldHint;

  /// Button label clearing a manual Wake-on-LAN MAC override so automatic discovery is used.
  ///
  /// In en, this message translates to:
  /// **'Use automatic'**
  String get devicesWolUseAutomatic;

  /// Validation error shown when the entered Wake-on-LAN MAC address is invalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid MAC address such as aa:bb:cc:dd:ee:ff.'**
  String get devicesWolInvalidMac;

  /// Title of the Install queue screen and tooltip of the toolbar button that opens it.
  ///
  /// In en, this message translates to:
  /// **'Install queue'**
  String get installQueueTitle;

  /// Accessible label of the toolbar button opening the Install queue, including how many install requests still wait to be sent.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Install queue} =1{Install queue, 1 request waiting} other{Install queue, {count} requests waiting}}'**
  String installQueueButtonSemantics(int count);

  /// Heading shown when the install queue is empty.
  ///
  /// In en, this message translates to:
  /// **'Nothing waiting to install'**
  String get installQueueEmptyTitle;

  /// Explanation shown when the install queue is empty.
  ///
  /// In en, this message translates to:
  /// **'Scan a game QR code or add a download link. If your computer is offline, Caskade keeps the request here and sends it when the computer is back.'**
  String get installQueueEmptyBody;

  /// Button opening the camera scanner for game install and pairing QR codes (opens a sheet, so it ends with an ellipsis).
  ///
  /// In en, this message translates to:
  /// **'Scan QR code…'**
  String get installQueueScanButton;

  /// Button opening a dialog to type or paste a game download link.
  ///
  /// In en, this message translates to:
  /// **'Add URL…'**
  String get installQueueAddUrlButton;

  /// Menu action removing install requests that were already sent to the computer.
  ///
  /// In en, this message translates to:
  /// **'Clear completed'**
  String get installQueueClearCompleted;

  /// Menu action opening a confirmation dialog to remove every install request in the queue.
  ///
  /// In en, this message translates to:
  /// **'Clear all…'**
  String get installQueueClearAll;

  /// Title of the dialog confirming that every queued install request is removed.
  ///
  /// In en, this message translates to:
  /// **'Clear the install queue?'**
  String get installQueueClearAllTitle;

  /// Body of the dialog confirming that every queued install request is removed.
  ///
  /// In en, this message translates to:
  /// **'This removes every install request saved on this phone. Requests already sent stay on your computer until you confirm or dismiss them there.'**
  String get installQueueClearAllBody;

  /// Destructive button confirming that every queued install request is removed.
  ///
  /// In en, this message translates to:
  /// **'Clear all'**
  String get installQueueClearAllConfirm;

  /// Tooltip of the Install queue overflow menu.
  ///
  /// In en, this message translates to:
  /// **'More actions'**
  String get installQueueMoreActions;

  /// Tooltip of the menu with actions for one queued install request.
  ///
  /// In en, this message translates to:
  /// **'Actions for {label}'**
  String installQueueItemActions(String label);

  /// Button sending every waiting install request to an online computer.
  ///
  /// In en, this message translates to:
  /// **'Send all'**
  String get installQueueSendAll;

  /// Menu action sending one queued install request right away.
  ///
  /// In en, this message translates to:
  /// **'Send now'**
  String get installQueueSendNow;

  /// Menu action opening a dialog to choose another computer for a queued install request.
  ///
  /// In en, this message translates to:
  /// **'Change device…'**
  String get installQueueChangeDevice;

  /// Menu action moving a queued install request to the front of the queue.
  ///
  /// In en, this message translates to:
  /// **'Move to top'**
  String get installQueueMoveToTop;

  /// Menu action removing (cancelling) a queued install request.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get installQueueRemove;

  /// Name shown for install requests whose computer is no longer paired.
  ///
  /// In en, this message translates to:
  /// **'Unpaired device'**
  String get installQueueUnknownDevice;

  /// Title of the dialog choosing which computer gets a queued install request.
  ///
  /// In en, this message translates to:
  /// **'Choose a device'**
  String get installQueueDeviceSelectTitle;

  /// Status badge for an install request waiting to be sent.
  ///
  /// In en, this message translates to:
  /// **'Queued'**
  String get installQueueStatusQueued;

  /// Status badge for an install request being sent right now.
  ///
  /// In en, this message translates to:
  /// **'Sending'**
  String get installQueueStatusSending;

  /// Status badge for an install request the computer received; it now waits for confirmation there.
  ///
  /// In en, this message translates to:
  /// **'Sent'**
  String get installQueueStatusSent;

  /// Status badge for an install request the computer refused.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get installQueueStatusFailed;

  /// When an install request was added to the queue, with a relative time such as 5 min ago.
  ///
  /// In en, this message translates to:
  /// **'Added {time}'**
  String installQueueAddedAt(String time);

  /// Shown on a queued install request when the computer was offline or the connection dropped.
  ///
  /// In en, this message translates to:
  /// **'Could not reach the computer. Caskade sends it when the computer is back.'**
  String get installQueueErrorUnreachable;

  /// Shown when an online computer does not accept install requests from the companion.
  ///
  /// In en, this message translates to:
  /// **'The computer is not taking install requests. Turn on remote control there, sign in with an account that may install games, or update Caskade.'**
  String get installQueueErrorNotAccepting;

  /// Shown when the computer refused an install request because remote control is off.
  ///
  /// In en, this message translates to:
  /// **'Remote control is turned off on the computer.'**
  String get installQueueErrorDisabled;

  /// Shown when the computer refused an install request because its account may not install.
  ///
  /// In en, this message translates to:
  /// **'The account signed in on the computer may not install games.'**
  String get installQueueErrorForbidden;

  /// Shown when the computer refused the link of an install request.
  ///
  /// In en, this message translates to:
  /// **'The computer cannot install from this link.'**
  String get installQueueErrorInvalidUrl;

  /// Shown when the computer could not queue an install request.
  ///
  /// In en, this message translates to:
  /// **'The computer could not take the request. Try again.'**
  String get installQueueErrorUnavailable;

  /// Shown when the computer refused an install request without saying why.
  ///
  /// In en, this message translates to:
  /// **'The computer refused the request.'**
  String get installQueueErrorRefused;

  /// Shown on an install request whose computer was forgotten.
  ///
  /// In en, this message translates to:
  /// **'That computer is no longer paired. Choose another device.'**
  String get installQueueErrorUnknownDevice;

  /// Banner offering to send queued install requests to a computer that came back online.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{deviceName} is back. Send its waiting install?} other{{deviceName} is back. Send its {count} waiting installs?}}'**
  String installQueueReconnectPrompt(int count, String deviceName);

  /// Button hiding the banner that offers to send queued install requests.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get installQueueReconnectDismiss;

  /// Confirmation after sending every waiting install request to a computer.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Nothing was sent.} =1{Sent 1 install request.} other{Sent {count} install requests.}}'**
  String installQueueSentCount(int count);

  /// Confirmation that an install request reached the computer, which asks its user to confirm.
  ///
  /// In en, this message translates to:
  /// **'Sent to {deviceName}. Confirm the install there.'**
  String installResultSent(String deviceName);

  /// Confirmation that an install request was saved because the computer is offline.
  ///
  /// In en, this message translates to:
  /// **'{deviceName} is offline. Saved to the install queue.'**
  String installResultQueuedOffline(String deviceName);

  /// Confirmation that an install request was saved because the online computer does not accept install requests.
  ///
  /// In en, this message translates to:
  /// **'{deviceName} is not taking install requests right now. Saved to the install queue.'**
  String installResultQueuedNotAccepting(String deviceName);

  /// Shown when the computer refused an install request, followed by the reason.
  ///
  /// In en, this message translates to:
  /// **'{deviceName} did not take the request. {reason}'**
  String installResultRefused(String deviceName, String reason);

  /// Shown when the same link is already queued for the same computer.
  ///
  /// In en, this message translates to:
  /// **'That link is already waiting in the install queue.'**
  String get installResultDuplicate;

  /// Snack bar action opening the Install queue screen.
  ///
  /// In en, this message translates to:
  /// **'View queue'**
  String get installResultViewQueue;

  /// Title of the sheet confirming an install link before it is sent.
  ///
  /// In en, this message translates to:
  /// **'Install this game?'**
  String get installConfirmTitle;

  /// Explanation in the install confirmation sheet that the computer asks again before downloading.
  ///
  /// In en, this message translates to:
  /// **'Caskade on your computer asks you to confirm before anything downloads.'**
  String get installConfirmBody;

  /// Where an install link downloads from: the web host only, never the full link.
  ///
  /// In en, this message translates to:
  /// **'Download from {host}'**
  String installConfirmWebSource(String host);

  /// Label for an install link that is a BitTorrent magnet link.
  ///
  /// In en, this message translates to:
  /// **'Magnet link'**
  String get installConfirmMagnetSource;

  /// Label of the optional name field for an install request.
  ///
  /// In en, this message translates to:
  /// **'Name (optional)'**
  String get installConfirmNameLabel;

  /// Heading above the list of paired computers that can get the install request.
  ///
  /// In en, this message translates to:
  /// **'Install on'**
  String get installConfirmTargetHeading;

  /// Button sending an install request to an online computer right away.
  ///
  /// In en, this message translates to:
  /// **'Send to {deviceName}'**
  String installConfirmSend(String deviceName);

  /// Button saving an install request until the chosen computer can take it.
  ///
  /// In en, this message translates to:
  /// **'Add to queue'**
  String get installConfirmQueue;

  /// Note in the install confirmation sheet when the chosen computer is offline.
  ///
  /// In en, this message translates to:
  /// **'{deviceName} is offline. Caskade saves the request and sends it when the computer is back.'**
  String installConfirmOfflineNote(String deviceName);

  /// Note in the install confirmation sheet when the chosen computer is online but does not accept install requests.
  ///
  /// In en, this message translates to:
  /// **'{deviceName} is not taking install requests right now. Caskade saves the request so you can send it later.'**
  String installConfirmNotAcceptingNote(String deviceName);

  /// Shown in the install confirmation sheet when no computer is paired.
  ///
  /// In en, this message translates to:
  /// **'Pair a computer first to install games on it.'**
  String get installConfirmNoDevices;

  /// Title of the dialog for typing or pasting a game download link.
  ///
  /// In en, this message translates to:
  /// **'Add a download link'**
  String get installUrlDialogTitle;

  /// Explanation of which links the Add URL dialog accepts.
  ///
  /// In en, this message translates to:
  /// **'Paste an https, http or magnet link, or a caskade://install link.'**
  String get installUrlDialogBody;

  /// Label of the download link text field.
  ///
  /// In en, this message translates to:
  /// **'Link'**
  String get installUrlFieldLabel;

  /// Placeholder shown in the download link text field.
  ///
  /// In en, this message translates to:
  /// **'https://…'**
  String get installUrlFieldHint;

  /// Button validating the typed link and opening the install confirmation sheet.
  ///
  /// In en, this message translates to:
  /// **'Continue…'**
  String get installUrlContinue;

  /// Validation error when no install link was entered.
  ///
  /// In en, this message translates to:
  /// **'Enter a link to install from.'**
  String get installLinkErrorEmpty;

  /// Validation error when an install link is too long.
  ///
  /// In en, this message translates to:
  /// **'That link is too long to send.'**
  String get installLinkErrorTooLong;

  /// Validation error when the text is not a link.
  ///
  /// In en, this message translates to:
  /// **'That does not look like a link.'**
  String get installLinkErrorMalformed;

  /// Validation error for file links, file paths and caskade://install?path= links, which the companion may not send.
  ///
  /// In en, this message translates to:
  /// **'Caskade cannot install from a file path. Use a web or magnet link.'**
  String get installLinkErrorLocalPath;

  /// Validation error for an http or https link without a host or with credentials.
  ///
  /// In en, this message translates to:
  /// **'That web link needs a host and must not include a user name or password.'**
  String get installLinkErrorInvalidWebUrl;

  /// Validation error for a magnet link without a BitTorrent info hash.
  ///
  /// In en, this message translates to:
  /// **'A magnet link needs a BitTorrent info hash (xt=urn:btih:…).'**
  String get installLinkErrorMagnetWithoutHash;

  /// Validation error for a malformed caskade://install link.
  ///
  /// In en, this message translates to:
  /// **'A caskade://install link needs one ?url= with a web or magnet link.'**
  String get installLinkErrorInvalidDeepLink;

  /// Validation error for links of other kinds, such as ftp.
  ///
  /// In en, this message translates to:
  /// **'Caskade can install from https, http and magnet links only.'**
  String get installLinkErrorUnsupportedScheme;

  /// Title of the dialog explaining why an opened caskade://install link cannot be used.
  ///
  /// In en, this message translates to:
  /// **'Cannot install from this link'**
  String get installLinkInvalidTitle;

  /// Title of the camera scanner that accepts game install and pairing QR codes.
  ///
  /// In en, this message translates to:
  /// **'Scan QR code'**
  String get qrScannerInstallTitle;

  /// Instructions in the camera scanner that accepts game install and pairing QR codes.
  ///
  /// In en, this message translates to:
  /// **'Point your camera at a game install QR code or a Caskade pairing code.'**
  String get qrScannerInstallSubtitle;

  /// Notice when the scanned QR code is neither an install link nor a pairing code.
  ///
  /// In en, this message translates to:
  /// **'That QR code is not a game download link or a Caskade pairing code.'**
  String get qrScannerNotInstallNotice;

  /// Button closing the scanner and opening the dialog to type a download link.
  ///
  /// In en, this message translates to:
  /// **'Add URL instead…'**
  String get qrScannerAddUrlInstead;

  /// Accessible label without ellipsis for the Add URL instead button.
  ///
  /// In en, this message translates to:
  /// **'Add URL instead'**
  String get qrScannerAddUrlInsteadSemantics;

  /// Button on a game page, and the title of its sheet, for streaming the game from the connected computer to this phone through the Moonlight app.
  ///
  /// In en, this message translates to:
  /// **'Stream to this phone'**
  String get streamToPhone;

  /// Button opening the steps that set up Moonlight on this phone for streaming from the connected computer.
  ///
  /// In en, this message translates to:
  /// **'Set up streaming…'**
  String get streamSetUpPrompt;

  /// Accessible label without ellipsis for the Set up streaming button.
  ///
  /// In en, this message translates to:
  /// **'Set up streaming'**
  String get streamSetUpSemantics;

  /// Introduction at the top of the streaming sheet. Moonlight is the name of a separate streaming app.
  ///
  /// In en, this message translates to:
  /// **'Moonlight plays {gameTitle} from {instanceName} on this phone, over your home network.'**
  String streamSheetIntro(String gameTitle, String instanceName);

  /// First step of the streaming setup, shown when Moonlight may not be installed.
  ///
  /// In en, this message translates to:
  /// **'Get Moonlight, the free streaming app.'**
  String get streamStepGetMoonlight;

  /// First step of the streaming setup, shown when Moonlight is already installed.
  ///
  /// In en, this message translates to:
  /// **'Moonlight is installed.'**
  String get streamMoonlightInstalled;

  /// Button opening Moonlight's page in the phone's app store.
  ///
  /// In en, this message translates to:
  /// **'Get Moonlight'**
  String get streamActionGetMoonlight;

  /// Second step of the streaming setup.
  ///
  /// In en, this message translates to:
  /// **'Open Moonlight and choose {instanceName}.'**
  String streamStepChoosePc(String instanceName);

  /// Button opening the Moonlight app.
  ///
  /// In en, this message translates to:
  /// **'Open Moonlight'**
  String get streamActionOpenMoonlight;

  /// Third step of the streaming setup, when the code can be sent from this phone.
  ///
  /// In en, this message translates to:
  /// **'Moonlight shows a four-digit code. Enter it here.'**
  String get streamStepEnterCode;

  /// Third step of the streaming setup, when the code must be typed on the computer itself.
  ///
  /// In en, this message translates to:
  /// **'Moonlight shows a four-digit code. Enter it on {instanceName} in Settings → Streaming.'**
  String streamStepEnterCodeOnHost(String instanceName);

  /// Label of the field for the four-digit pairing code Moonlight shows.
  ///
  /// In en, this message translates to:
  /// **'Code from Moonlight'**
  String get streamCodeLabel;

  /// Shown after the pairing code was accepted.
  ///
  /// In en, this message translates to:
  /// **'Moonlight is paired with {instanceName}.'**
  String streamPaired(String instanceName);

  /// Last step of the streaming setup on Android, where Caskade can open the game in Moonlight.
  ///
  /// In en, this message translates to:
  /// **'Then press Stream to play.'**
  String get streamStepStart;

  /// Last step of the streaming setup on iPhone and iPad, where the user picks the game in Moonlight.
  ///
  /// In en, this message translates to:
  /// **'Then choose {appName} in Moonlight.'**
  String streamStepChooseGame(String appName);

  /// Button starting the game in Moonlight on this phone.
  ///
  /// In en, this message translates to:
  /// **'Stream'**
  String get streamActionStream;

  /// Note in the streaming sheet on iOS, where Moonlight can't be opened from another app.
  ///
  /// In en, this message translates to:
  /// **'On iPhone and iPad, Caskade can\'t open Moonlight for you yet.'**
  String get streamIosNote;

  /// Error when Moonlight couldn't be opened.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open Moonlight. Is it installed?'**
  String get streamCouldNotOpen;

  /// Error when the app store page for Moonlight couldn't be opened.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open the app store.'**
  String get streamCouldNotOpenStore;

  /// Error for a pairing code that isn't four digits.
  ///
  /// In en, this message translates to:
  /// **'The code is four digits.'**
  String get streamPairErrorInvalidCode;

  /// Error when the computer has no pending Moonlight pairing.
  ///
  /// In en, this message translates to:
  /// **'{instanceName} isn\'t waiting for a code. Choose {instanceName} in Moonlight first.'**
  String streamPairErrorNoRequest(String instanceName);

  /// Error when several devices are pairing with the computer at once.
  ///
  /// In en, this message translates to:
  /// **'Several devices are pairing with {instanceName}. Enter the code on {instanceName} in Settings → Streaming.'**
  String streamPairErrorSeveral(String instanceName);

  /// Error when the computer has streaming hosting off or not running.
  ///
  /// In en, this message translates to:
  /// **'{instanceName} isn\'t hosting streams right now.'**
  String streamPairErrorNotHosting(String instanceName);

  /// Error when the account signed in on the computer isn't an admin.
  ///
  /// In en, this message translates to:
  /// **'Only an admin can pair Moonlight. Sign in as an admin on {instanceName}, or enter the code there.'**
  String streamPairErrorForbidden(String instanceName);

  /// Error when remote control is turned off on the computer.
  ///
  /// In en, this message translates to:
  /// **'{instanceName} doesn\'t take remote control requests. Enter the code there instead.'**
  String streamPairErrorDisabled(String instanceName);

  /// Error when pairing failed for another reason.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t pair Moonlight. Try again.'**
  String get streamPairErrorGeneric;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'sv'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'sv':
      return AppLocalizationsSv();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
