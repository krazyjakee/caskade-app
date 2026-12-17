// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Swedish (`sv`).
class AppLocalizationsSv extends AppLocalizations {
  AppLocalizationsSv([String locale = 'sv']) : super(locale);

  @override
  String get appTitle => 'Caskade';

  @override
  String get navHome => 'Hem';

  @override
  String get navLibrary => 'Bibliotek';

  @override
  String get navRemote => 'Fjärrkontroll';

  @override
  String get navDevices => 'Enheter';

  @override
  String get actionAppearance => 'Utseende…';

  @override
  String get tooltipDismissNotice => 'Avfärda meddelande';

  @override
  String get actionCancel => 'Avbryt';

  @override
  String get actionClose => 'Stäng';

  @override
  String get actionClear => 'Rensa';

  @override
  String get actionSend => 'Skicka';

  @override
  String get actionTryAgain => 'Försök igen';

  @override
  String get actionPlay => 'Spela';

  @override
  String get actionStop => 'Stoppa';

  @override
  String get actionStopConfirm => 'Stoppa…';

  @override
  String get actionSyncNow => 'Synka nu';

  @override
  String get actionWake => 'Väck';

  @override
  String get actionPair => 'Parkoppla';

  @override
  String get actionPairPrompt => 'Parkoppla…';

  @override
  String get actionForget => 'Glöm';

  @override
  String get actionForgetPrompt => 'Glöm…';

  @override
  String get actionOpenSettings => 'Öppna inställningar';

  @override
  String get tooltipClearSearch => 'Rensa sökning';

  @override
  String get tooltipAddToFavourites => 'Lägg till i favoriter';

  @override
  String get tooltipRemoveFromFavourites => 'Ta bort från favoriter';

  @override
  String get fallbackYourComputer => 'din dator';

  @override
  String get gameStatusInstalled => 'Installerat';

  @override
  String get gameStatusAvailable => 'Redo att installera';

  @override
  String get gameStatusEmulated => 'Emulerat';

  @override
  String get gameStatusMissing => 'Saknas';

  @override
  String get libraryFilterAll => 'Alla spel';

  @override
  String get libraryFilterInstalled => 'Installerade';

  @override
  String get libraryFilterRecentlyPlayed => 'Nyligen spelade';

  @override
  String get libraryFilterEmulated => 'Emulerade';

  @override
  String get libraryFilterFavourites => 'Favoriter';

  @override
  String get librarySortRecentlyPlayed => 'Nyligen spelade';

  @override
  String get librarySortTitle => 'Titel';

  @override
  String get librarySortPlaytime => 'Speltid';

  @override
  String get linkQualityLan => 'LAN';

  @override
  String get linkQualityDirect => 'Direkt';

  @override
  String get linkQualityRelay => 'Relä';

  @override
  String get linkQualityReconnecting => 'Återansluter';

  @override
  String get linkQualityOffline => 'Offline';

  @override
  String get deviceKindDesktop => 'Stationär dator';

  @override
  String get deviceKindLaptop => 'Bärbar dator';

  @override
  String get deviceKindHandheld => 'Handhållen';

  @override
  String get deviceKindTv => 'TV';

  @override
  String get statusStarting => 'Startar…';

  @override
  String get statusStopping => 'Stoppar…';

  @override
  String get statusRunningNow => 'Körs nu';

  @override
  String get statusWaking => 'Väcker…';

  @override
  String statusWakingElapsed(int seconds) {
    return 'Väcker… $seconds s';
  }

  @override
  String get padActionUp => 'Upp';

  @override
  String get padActionDown => 'Ned';

  @override
  String get padActionLeft => 'Vänster';

  @override
  String get padActionRight => 'Höger';

  @override
  String get padActionConfirm => 'Välj (A)';

  @override
  String get padActionBack => 'Tillbaka (B)';

  @override
  String get padActionQuickLook => 'Snabbtitt (X)';

  @override
  String get padActionSearch => 'Sök (Y)';

  @override
  String get padActionMenu => 'Meny (Start)';

  @override
  String get padActionView => 'Vy (Select)';

  @override
  String get padActionTabPrev => 'Föregående flik (LB)';

  @override
  String get padActionTabNext => 'Nästa flik (RB)';

  @override
  String get padActionPagePrev => 'Sida upp (LT)';

  @override
  String get padActionPageNext => 'Sida ned (RT)';

  @override
  String get padActionGuide => 'Guide';

  @override
  String get remoteViewHome => 'Hem';

  @override
  String get remoteViewLibrary => 'Bibliotek';

  @override
  String get remoteViewCollections => 'Samlingar';

  @override
  String get remoteViewStore => 'Butik';

  @override
  String get remoteViewSettings => 'Inställningar';

  @override
  String get playtimeNeverPlayed => 'Aldrig spelat';

  @override
  String get playtimeUnderOneMinute => '< 1 min';

  @override
  String playtimeMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String playtimeHours(int hours) {
    return '$hours h';
  }

  @override
  String playtimeHoursMinutes(int hours, int minutes) {
    return '$hours h $minutes min';
  }

  @override
  String get playtimeZeroShort => '0 min';

  @override
  String get homeInstanceControlsHeading => 'Instanskontroller';

  @override
  String get homeConsoleModeTitle => 'Konsolläge';

  @override
  String homeConsoleModeActiveSubtitle(String instanceName) {
    return 'Helskärmsläge för handkontroll aktivt på $instanceName';
  }

  @override
  String homeConsoleModeDesktopSubtitle(String instanceName) {
    return 'Skrivbordsfönster aktivt på $instanceName';
  }

  @override
  String get homeActiveSessionControlsTitle => 'Kontroller för aktiv session';

  @override
  String get homeActiveSessionPermissionDenied =>
      'Aviseringar är avstängda i systeminställningarna';

  @override
  String get homeActiveSessionSubtitle =>
      'Visa en pågående avisering medan ett spel körs';

  @override
  String get homeOpenRemote => 'Öppna fjärrkontroll';

  @override
  String get homeRecentlyPlayedShelf => 'Nyligen spelade';

  @override
  String get homeDemoBadge => 'Demo';

  @override
  String homeSignedInSubtitle(String osLabel, String account) {
    return '$osLabel · Inloggad som $account';
  }

  @override
  String homeWaitingForLan(String instanceName) {
    return 'Väntar på att $instanceName ska svara på LAN…';
  }

  @override
  String get homeConnecting => 'Ansluter…';

  @override
  String get homeStartupFailure => 'Kunde inte läsa in dina enheter';

  @override
  String get homeStartupHint =>
      'Kontrollera nätverksanslutningen och försök igen.';

  @override
  String get homeNoNetwork =>
      'Anslut till ett nätverk. Caskade försöker igen automatiskt.';

  @override
  String homeOfflineHint(String instanceName) {
    return 'Kontrollera att $instanceName är vaken, ansluten till nätverket och kör Caskade.';
  }

  @override
  String get homeEyebrowStarting => 'STARTAR';

  @override
  String get homeEyebrowStopping => 'STOPPAR';

  @override
  String get homeEyebrowNowPlaying => 'SPELAR NU';

  @override
  String get homeEyebrowContinuePlaying => 'FORTSÄTT SPELA';

  @override
  String get homeControlOnTv => 'Styr på TV';

  @override
  String homePlayOnInstance(String instanceName) {
    return 'Spela på $instanceName';
  }

  @override
  String get homeEmptyTitle => 'Parkoppla med din Caskade-dator';

  @override
  String get homeEmptyBody =>
      'Anslut direkt över ditt hemnätverk för att bläddra i ditt bibliotek, starta spel och styra konsolläget från din telefon.';

  @override
  String get homePairDeviceButton => 'Parkoppla en enhet';

  @override
  String get librarySearchHint => 'Sök spel, plattformar eller genrer';

  @override
  String get librarySortTooltip => 'Sortera bibliotek';

  @override
  String get librarySyncingLabel => 'Synkar bibliotek…';

  @override
  String librarySyncingProgress(String synced, String total) {
    return 'Synkar bibliotek… $synced / $total';
  }

  @override
  String get libraryOfflineSnapshot => 'Offline-ögonblicksbild';

  @override
  String get libraryCachedSingle => '1 cachat';

  @override
  String libraryCachedCount(String count) {
    return '$count cachade';
  }

  @override
  String libraryCachedFilteredCount(String visible, String cached) {
    return '$visible / $cached cachade';
  }

  @override
  String get libraryNoMatchingGames => 'Inga spel matchar det filtret.';

  @override
  String get libraryQuickLookHeader => 'SNABBTITT';

  @override
  String get libraryQuickLookOpenFullPageTooltip => 'Öppna hela sidan';

  @override
  String get libraryQuickLookCloseTooltip => 'Stäng snabbtitt';

  @override
  String get libraryQuickLookTitle => 'Snabbtitt';

  @override
  String get libraryQuickLookEmptyBody =>
      'Välj ett spel för att visa detaljer, versioner och speltid.';

  @override
  String get gameDetailTitleFallback => 'Speldetaljer';

  @override
  String get gameDetailUnavailable => 'Speldetaljer är inte tillgängliga.';

  @override
  String gameDetailLaunchTarget(String releaseLabel) {
    return 'Startmål: $releaseLabel';
  }

  @override
  String gameDetailOfflineFallback(String instanceName) {
    return '$instanceName är offline. Visar cachade sammanfattningsdetaljer.';
  }

  @override
  String get gameDetailCachedFallback =>
      'Visar cachade sammanfattningsdetaljer.';

  @override
  String get gameDetailReleasesHeading => 'VERSIONER';

  @override
  String get gameDetailInstallLaunchHeading => 'INSTALLERA & STARTA';

  @override
  String gameDetailReleasesCount(int count) {
    return '$count poster';
  }

  @override
  String gameDetailChooseReleasePrompt(String instanceName) {
    return 'Välj vilken version som ska startas på $instanceName.';
  }

  @override
  String get gameDetailPreferredBadge => 'Föredragen';

  @override
  String get gameDetailAboutHeading => 'OM';

  @override
  String get gameDetailPlaytimeHeading => 'SPELTID';

  @override
  String get gameDetailNoPlaytimeYet => 'Ingen speltid registrerad ännu.';

  @override
  String gameDetailTotalPlaytime(String duration) {
    return 'Total registrerad speltid: $duration.';
  }

  @override
  String get gameDetailRecentSessionsHeading => 'Senaste sessioner';

  @override
  String get gameDetailSavesAchievementsHeading => 'SPARFILER & PRESTATIONER';

  @override
  String get gameDetailReadOnlyBadge => 'Skrivskyddad';

  @override
  String get gameDetailSavesHeading => 'Sparfiler';

  @override
  String get gameDetailSavesOfflinePrompt =>
      'Anslut till din Caskade-dator för att se synkstatus för sparfiler.';

  @override
  String get gameDetailSavesEmpty =>
      'Ingen synkmetadata för sparfiler är cachad för det här spelet.';

  @override
  String gameDetailSaveSlotCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sparplatser',
      one: '1 sparplats',
    );
    return '$_temp0';
  }

  @override
  String gameDetailSyncedRelative(String relativeTime) {
    return 'Synkad $relativeTime';
  }

  @override
  String get gameDetailNotSyncedYet => 'Inte synkad ännu';

  @override
  String get gameDetailSavesReadOnlyNote =>
      'Skrivskyddad översikt från din parkopplade Caskade-värd. Hantera sparfiler på datorn.';

  @override
  String get gameDetailAchievementsHeading => 'Prestationer';

  @override
  String get gameDetailAchievementsOfflinePrompt =>
      'Anslut till din Caskade-dator för att se cachade prestationer.';

  @override
  String get gameDetailAchievementsEmpty =>
      'Ingen cachad prestationssammanfattning för det här spelet.';

  @override
  String gameDetailAchievementsUnlocked(
    int unlocked,
    int total,
    int percentage,
  ) {
    return '$unlocked / $total upplåsta ($percentage %)';
  }

  @override
  String get gameDetailRecentlyUnlockedHeading => 'Nyligen upplåsta';

  @override
  String get relativeDateToday => 'Idag';

  @override
  String get relativeDateYesterday => 'Igår';

  @override
  String relativeDateDaysAgo(int days) {
    return 'för $days dagar sedan';
  }

  @override
  String relativeDateFull(int day, String month, int year) {
    String _temp0 = intl.Intl.selectLogic(month, {
      'jan': 'jan',
      'feb': 'feb',
      'mar': 'mar',
      'apr': 'apr',
      'may': 'maj',
      'jun': 'jun',
      'jul': 'jul',
      'aug': 'aug',
      'sep': 'sep',
      'oct': 'okt',
      'nov': 'nov',
      'other': 'dec',
    });
    return '$day $_temp0 $year';
  }

  @override
  String get relativeTimeJustNow => 'nyss';

  @override
  String relativeTimeMinutesAgo(int minutes) {
    return 'för $minutes min sedan';
  }

  @override
  String relativeTimeHoursAgo(int hours) {
    return 'för $hours tim sedan';
  }

  @override
  String get relativeTimeYesterday => 'igår';

  @override
  String relativeTimeDaysAgo(int days) {
    return 'för $days dagar sedan';
  }

  @override
  String get remoteNoConnectedInstance => 'Ingen ansluten instans';

  @override
  String remoteControllingInstance(String instanceName) {
    return 'Styr $instanceName';
  }

  @override
  String remoteInstanceOffline(String instanceName) {
    return '$instanceName är offline';
  }

  @override
  String remoteActionOnInstance(String action, String instanceName) {
    return '$action → $instanceName';
  }

  @override
  String remoteOpenedViewOnInstance(String view, String instanceName) {
    return 'Öppnade $view på $instanceName';
  }

  @override
  String remoteSubmittedOnInstance(String instanceName) {
    return 'Skickade på $instanceName';
  }

  @override
  String remoteClearedInputOnInstance(String instanceName) {
    return 'Rensade inmatning → $instanceName';
  }

  @override
  String remoteSubmittedPreviewOnInstance(String preview, String instanceName) {
    return 'Skickade \"$preview\" → $instanceName';
  }

  @override
  String remoteTypedPreviewOnInstance(String preview, String instanceName) {
    return 'Skrev \"$preview\" → $instanceName';
  }

  @override
  String get remoteSwitchedConsoleMode => 'Bytte till konsolläge';

  @override
  String get remoteSwitchedDesktopMode => 'Bytte till skrivbordsläge';

  @override
  String get remotePageUp => 'Sida upp';

  @override
  String get remotePageDown => 'Sida ned';

  @override
  String get remotePreviousTab => 'Föregående flik';

  @override
  String get remoteNextTab => 'Nästa flik';

  @override
  String get remoteNavigateUp => 'Navigera upp';

  @override
  String get remoteNavigateDown => 'Navigera ned';

  @override
  String get remoteNavigateLeft => 'Navigera vänster';

  @override
  String get remoteNavigateRight => 'Navigera höger';

  @override
  String get remoteSelect => 'Välj';

  @override
  String get remoteBack => 'Tillbaka';

  @override
  String get remoteQuickLook => 'Snabbtitt';

  @override
  String get remoteSearch => 'Sök';

  @override
  String get remoteView => 'Vy';

  @override
  String get remoteMenu => 'Meny';

  @override
  String get remoteGuide => 'Guide';

  @override
  String get remoteKeyboardButton => 'Tangentbord…';

  @override
  String get remoteKeyboardSemantics => 'Tangentbord';

  @override
  String keyboardSearchTitle(String targetName) {
    return 'Sök på $targetName';
  }

  @override
  String keyboardForTitle(String targetName) {
    return 'Tangentbord för $targetName';
  }

  @override
  String get keyboardInstantSearchHint =>
      'Direktsökning filtrerar medan du skriver.';

  @override
  String keyboardSendHint(String targetName) {
    return 'Tryck på Skicka för att skicka text till $targetName.';
  }

  @override
  String get keyboardSearchFieldHint => 'Skriv en speltitel…';

  @override
  String keyboardTextFieldHint(String targetName) {
    return 'Skriv text för $targetName…';
  }

  @override
  String keyboardBytesRemaining(int count) {
    return '$count byte kvar';
  }

  @override
  String get keyboardInstantSearchLabel => 'Direktsökning';

  @override
  String get devicesPairedHeading => 'Parkopplade enheter';

  @override
  String get devicesScanQrButton => 'Skanna QR-kod…';

  @override
  String get devicesPairWithLinkButton => 'Parkoppla med länk…';

  @override
  String get devicesNoPairedEmpty =>
      'Inga parkopplade enheter ännu. Parkoppla med en Caskade-dator i närheten nedan, skanna en QR-kod eller klistra in en parkopplingslänk.';

  @override
  String get devicesNearbyHeading => 'I närheten i ditt nätverk';

  @override
  String get devicesNearbyDescription =>
      'Hittas automatiskt via lokal mDNS. Båda enheterna visar en 6-siffrig kod för bekräftelse.';

  @override
  String get devicesLookingForNearby =>
      'Letar efter Caskade-instanser i närheten…';

  @override
  String get devicesAboutLegalHeading => 'Om & juridik';

  @override
  String get devicesAboutTileTitle => 'Om Caskade Companion';

  @override
  String get devicesAboutTileSubtitle =>
      'Version, integritetspolicy och öppen källkodslicenser';

  @override
  String devicesForgetDialogTitle(String deviceName) {
    return 'Glöm $deviceName?';
  }

  @override
  String devicesForgetDialogBody(String deviceName) {
    return 'Det här avslutar parkopplingen med $deviceName. Inget raderas på någon av enheterna och du kan parkoppla igen senare.';
  }

  @override
  String devicesPlayingGame(String gameTitle) {
    return 'Spelar $gameTitle';
  }

  @override
  String get devicesControlButton => 'Styr';

  @override
  String get devicesActiveBadge => 'Aktiv';

  @override
  String pairingCodeTitle(String deviceName) {
    return 'Parkoppla med $deviceName';
  }

  @override
  String pairingCodeInstructions(String deviceName, String osLabel) {
    return 'Kontrollera att $deviceName ($osLabel) visar samma 6-siffriga kod innan du bekräftar.';
  }

  @override
  String get pairingCodesMatch => 'Koderna stämmer';

  @override
  String get pairingLinkDialogTitle => 'Parkoppla med länk';

  @override
  String get pairingLinkDialogDescription =>
      'Klistra in en engångslänk för parkoppling från Inställningar → Enheter i Caskade.';

  @override
  String get pairingLinkFieldHint => 'caskade://pair?t=caskadepair…';

  @override
  String get pairingInvalidLinkTitle => 'Ogiltig parkopplingslänk';

  @override
  String get pairingInvalidLinkDefaultMessage =>
      'Den länken ser inte ut som en Caskade-parkopplingslänk. Kontrollera att du kopierade hela länken.';

  @override
  String get pairingFallbackTarget => 'Caskade-dator';

  @override
  String pairingConfirmTitle(String target) {
    return 'Parkoppla med $target?';
  }

  @override
  String pairingConfirmDeepLinkBody(String target) {
    return 'Du öppnade en Caskade-parkopplingslänk för $target. Bekräfta för att parkoppla den här enheten och tillåta bibliotekssynk och fjärrstyrning.';
  }

  @override
  String pairingConfirmQrBody(String target) {
    return 'Du skannade en Caskade-parkopplings-QR-kod för $target. Bekräfta för att parkoppla den här enheten och tillåta bibliotekssynk och fjärrstyrning.';
  }

  @override
  String get pairingPeerIdLabel => 'ENHETS-ID';

  @override
  String get qrScannerTitle => 'Skanna parkopplings-QR-kod';

  @override
  String get qrScannerSubtitle =>
      'Rikta kameran mot QR-koden som visas i Inställningar → Enheter på din Caskade-dator.';

  @override
  String get qrScannerNotCaskadeNotice =>
      'Den där QR-koden är inte en Caskade-parkopplingskod. Rikta kameran mot QR-koden i Inställningar → Enheter.';

  @override
  String get qrScannerPasteInstead => 'Klistra in länk istället…';

  @override
  String get qrScannerCheckingCamera => 'Kontrollerar kameraåtkomst…';

  @override
  String get qrScannerPermissionNeededBadge => 'Behörighet krävs';

  @override
  String get qrScannerPermissionNeededTitle => 'Kamerabehörighet krävs';

  @override
  String get qrScannerPermissionNeededBody =>
      'Tillåt kameraåtkomst för att skanna en parkopplings-QR-kod. Kamerabilder stannar på den här enheten och sparas eller skickas aldrig någonstans.';

  @override
  String get qrScannerBlockedBadge => 'Kamera blockerad';

  @override
  String get qrScannerBlockedTitle => 'Kameraåtkomst är avstängd';

  @override
  String get qrScannerBlockedBody =>
      'Caskade saknar behörighet att använda kameran. Aktivera kameraåtkomst i systeminställningarna eller klistra in parkopplingslänken istället.';

  @override
  String get qrScannerUnavailableBadge => 'Inte tillgänglig';

  @override
  String get qrScannerUnavailableTitle => 'Kamera inte tillgänglig';

  @override
  String get qrScannerUnavailableBody =>
      'Ingen kamera är tillgänglig på den här enheten just nu. Kopiera parkopplingslänken från Caskade och klistra in den istället.';

  @override
  String get qrScannerCameraReady => 'Kamera redo';

  @override
  String get qrScannerAlignHint => 'Rikta in QR-koden i ramen';

  @override
  String get qrScannerLivePreviewSemantics => 'Livebild från kameran';

  @override
  String stopGameDialogTitle(String gameTitle) {
    return 'Stoppa $gameTitle?';
  }

  @override
  String stopGameDialogBody(String gameTitle, String instanceName) {
    return 'Det här avslutar $gameTitle på $instanceName. Osparade framsteg kan gå förlorade.';
  }

  @override
  String get stopGameKeepPlaying => 'Fortsätt spela';

  @override
  String get identityRecoveryMissingTitle => 'Enhetsidentitet saknas';

  @override
  String get identityRecoveryUnavailableTitle => 'Enhetsidentitet otillgänglig';

  @override
  String get identityRecoveryRepairingBadge => 'Omparkoppling krävs';

  @override
  String get identityRecoveryBody =>
      'Din enhetsidentitet kunde inte läsas. Att skapa en ny identitet kräver att du parkopplar dina Caskade-datorer på nytt.';

  @override
  String get identityRecoveryConfirmButton => 'Skapa ny identitet';

  @override
  String launchWaitAwaitingHeadline(String instanceName) {
    return 'Väntar på $instanceName';
  }

  @override
  String launchWaitStartingHeadline(String gameTitle) {
    return 'Startar $gameTitle…';
  }

  @override
  String launchWaitAwaitingDetail(String instanceName) {
    return 'Kontrollera skärmen på $instanceName — Caskade kan fråga efter administratörs-PIN, startval eller bekräftelse på sparfilskonflikt.';
  }

  @override
  String launchWaitStartingDetail(String instanceName) {
    return 'Väntar på $instanceName — kontrollera skärmen om Caskade frågar efter administratörs-PIN, startval eller sparfilskonflikt.';
  }

  @override
  String get appearanceTitle => 'Utseende';

  @override
  String get appearanceThemeHeading => 'Tema';

  @override
  String get appearanceThemeSubtitle =>
      'Inbyggda Caskade-paletter som matchar skrivbordsappen.';

  @override
  String get appearanceThemeNexusDescription =>
      'Indigo- och cyanaccenter, glaspaneler, HUD-ramar och ett svagt rutnät.';

  @override
  String get appearanceThemeCobaltDescription =>
      'Djup kobolt och rent vitt med pillerkontroller och mjukt rundade paneler.';

  @override
  String get appearanceThemeEmeraldDescription =>
      'Nästan svart och klar smaragd med skarpa kvadratiska rutor och tydliga accenter.';

  @override
  String get appearanceThemeEngageDescription =>
      'Klart vitt och ljusgrått med lekfulla röda och blågröna accenter.';

  @override
  String appearanceThemeSemantics(String themeName) {
    return 'Temat $themeName';
  }

  @override
  String get appearanceToneLight => 'Ljust';

  @override
  String get appearanceToneDark => 'Mörkt';

  @override
  String get appearanceAccentHeading => 'Accentfärg';

  @override
  String appearanceAccentContrastBadge(String ratio) {
    return '$ratio:1 kontrast';
  }

  @override
  String get appearanceAccentSubtitle =>
      'Accenter behåller minst 3:1 i kontrast mot ytor.';

  @override
  String get appearanceAccentThemeDefault => 'Temats standard';

  @override
  String appearanceAccentSwatchSemantics(String swatchName) {
    return 'Accentfärg $swatchName';
  }

  @override
  String appearanceAccentAdjustedNote(String themeName) {
    return 'Justerad något för att behålla >= 3:1 i läsbarhet på $themeName.';
  }

  @override
  String get swatchIndigo => 'Indigo';

  @override
  String get swatchCyan => 'Cyan';

  @override
  String get swatchEmerald => 'Smaragd';

  @override
  String get swatchCrimson => 'Karmosin';

  @override
  String get swatchAmber => 'Bärnsten';

  @override
  String get swatchViolet => 'Violett';

  @override
  String get swatchRose => 'Ros';

  @override
  String get swatchTeal => 'Blågrön';

  @override
  String get appearanceLayoutEffectsHeading => 'Layout & effekter';

  @override
  String get appearanceCompactDensityTitle => 'Kompakt täthet';

  @override
  String get appearanceCompactDensitySubtitle =>
      'Tätare avstånd och kortmarginaler för att visa mer på en gång';

  @override
  String get appearanceReducedEffectsTitle => 'Minskade effekter';

  @override
  String get appearanceReducedEffectsSubtitle =>
      'Stänger av bakgrundsrutnät, ljusglöd och HUD-hörnramar';

  @override
  String get appearanceLanguageHeading => 'Språk';

  @override
  String get appearanceLanguageSubtitle =>
      'Ändringar uppdaterar varje skärm direkt.';

  @override
  String get appearanceLanguageSystemDefault => 'Systemstandard';

  @override
  String get appearanceLanguageEnglishUk => 'English (UK)';

  @override
  String get appearanceLanguageSwedish => 'Svenska';

  @override
  String get appearancePreviewHeading => 'Förhandsvisning';

  @override
  String get appearanceDemoModeTitle => 'Demoförhandsvisning';

  @override
  String get appearanceDemoModeSubtitle =>
      'Använd exempelenheter istället för riktiga anslutningar';

  @override
  String get aboutTitle => 'Om';

  @override
  String aboutLoadError(String error) {
    return 'Kunde inte läsa in juridiska meddelanden: $error';
  }

  @override
  String get aboutTagline => 'Lokalförst-kompanjon för ditt Caskade-bibliotek';

  @override
  String aboutVersionOnly(String version) {
    return 'Version $version';
  }

  @override
  String aboutVersionWithBuild(String version, String buildNumber) {
    return 'Version $version (bygge $buildNumber)';
  }

  @override
  String get aboutNoTelemetryBadge => 'Ingen telemetri';

  @override
  String aboutSpdxLicenceLabel(String licence) {
    return '$licence-licens';
  }

  @override
  String get aboutPrivacyPolicyHeading => 'Integritetspolicy';

  @override
  String get aboutPrivacyPolicySubtitleFallback => 'Noll telemetri · Noll moln';

  @override
  String get aboutPrivacyPolicySummary =>
      'Caskade Companion samlar inte in några personuppgifter, kör inga analys- eller kraschspårare och använder inga molnservrar eller konton. Appen pratar direkt med de Caskade-datorer du parkopplar i ditt eget nätverk.';

  @override
  String get aboutReadFullPrivacyPolicy => 'Läs hela integritetspolicyn…';

  @override
  String get aboutLicenceHeading => 'Licens';

  @override
  String aboutLicenceDescription(String appName, String licence) {
    return '$appName är öppen källkod som släpps under $licence-licensen.';
  }

  @override
  String aboutViewSpdxLicence(String licence) {
    return 'Visa $licence-licens…';
  }

  @override
  String get aboutThirdPartyLicencesHeading => 'Tredjepartslicenser';

  @override
  String aboutLicencesCountOfTotal(int filtered, int total) {
    return '$filtered av $total';
  }

  @override
  String get aboutSearchLicencesHint => 'Sök paket, crates eller licenser';

  @override
  String aboutFilterAll(int count) {
    return 'Alla ($count)';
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
    return 'Typsnitt ($count)';
  }

  @override
  String get aboutBadgeDart => 'Dart';

  @override
  String get aboutBadgeRust => 'Rust';

  @override
  String get aboutBadgeFont => 'Typsnitt';

  @override
  String get aboutBadgeOther => 'Övrigt';

  @override
  String get aboutNoBundledFonts =>
      'Inga medföljande typsnittslicenser ingår i det här bygget. Eventuella medföljande typsnittsfamiljer visas här automatiskt.';

  @override
  String get aboutNoMatchingLicences => 'Inga matchande tredjepartslicenser.';

  @override
  String get privacySectionZeroTelemetryHeading => 'Noll telemetri, noll moln';

  @override
  String get privacySectionZeroTelemetryBody =>
      'Caskade Companion samlar inte in, lagrar, säljer eller delar några personuppgifter, användningsanalyser, reklamidentifierare eller diagnostisk telemetri. Det finns inget Caskade-konto och ingen central molntjänst.';

  @override
  String get privacySectionLocalDataHeading => 'Vad som stannar på din enhet';

  @override
  String get privacySectionLocalDataBody =>
      'Din enhetsidentitetsnyckel (ed25519) och parkopplingsbehörigheter per enhet lagras uteslutande i operativsystemets nyckelring (iOS Keychain eller Android Keystore). Metadata för parkopplade enheter och biblioteksvyn som hämtas från din egen Caskade-dator stannar lokalt på din enhet.';

  @override
  String get privacySectionCommunicationHeading => 'Hur enheter kommunicerar';

  @override
  String get privacySectionCommunicationBody =>
      'Caskade hittar närliggande instanser i ditt lokala nätverk med mDNS (_caskade._udp) och ansluter via totalsträckskrypterade iroh QUIC- och TLS 1.3-strömmar (caskade/sync/1). Om du aktiverar fjärrrelä på din värddator passerar endast totalsträckskrypterad trafik genom reläet.';

  @override
  String get privacySectionPermissionsHeading => 'Behörigheter';

  @override
  String get privacySectionPermissionsBody =>
      'Åtkomst till lokalt nätverk används enbart för att hitta och styra dina parkopplade Caskade-datorer. När du skannar en parkopplings-QR-kod behandlas kamerabilder enbart på enheten för att avkoda parkopplingslänken och sparas eller skickas aldrig.';

  @override
  String get privacySectionRemovingDataHeading => 'Ta bort dina uppgifter';

  @override
  String get privacySectionRemovingDataBody =>
      'Du kan när som helst återkalla en parkoppling med Glöm på skärmen Enheter. Avinstallation av Caskade Companion tar bort alla lokalt lagrade data och parkopplingsuppgifter från din enhet.';

  @override
  String appBarActiveInstanceSemantics(String instanceName, String status) {
    return '$instanceName, $status. Öppna Enheter';
  }

  @override
  String get semanticsLoading => 'Läser in';

  @override
  String get semanticsPairingInProgress => 'Parkopplar';

  @override
  String homeConnectionStatusButtonSemantics(String status) {
    return 'Anslutningsstatus: $status. Öppna Enheter';
  }

  @override
  String semanticsPlayGame(String gameTitle) {
    return 'Spela $gameTitle';
  }

  @override
  String semanticsStopGame(String gameTitle) {
    return 'Stoppa $gameTitle';
  }

  @override
  String get devicesScanQrSemantics => 'Skanna QR-kod';

  @override
  String get devicesPairWithLinkSemantics => 'Parkoppla med länk';

  @override
  String devicesPairDeviceSemantics(String deviceName) {
    return 'Parkoppla med $deviceName';
  }

  @override
  String devicesForgetDeviceSemantics(String deviceName) {
    return 'Glöm $deviceName';
  }

  @override
  String devicesControlDeviceSemantics(String deviceName) {
    return 'Styr $deviceName';
  }

  @override
  String devicesWakeDeviceSemantics(String deviceName) {
    return 'Väck $deviceName';
  }

  @override
  String devicesSyncDeviceSemantics(String deviceName) {
    return 'Synka $deviceName';
  }

  @override
  String pairingCodeValueSemantics(String spacedDigits) {
    return 'Verifieringskod: $spacedDigits';
  }

  @override
  String get qrScannerPasteInsteadSemantics => 'Klistra in länk istället';

  @override
  String get aboutReadFullPrivacyPolicySemantics =>
      'Läs hela integritetspolicyn';

  @override
  String aboutViewSpdxLicenceSemantics(String licence) {
    return 'Visa $licence-licens';
  }

  @override
  String get actionPowerPrompt => 'Ström…';

  @override
  String get actionSave => 'Spara';

  @override
  String powerButtonSemantics(String instanceName) {
    return 'Strömalternativ för $instanceName';
  }

  @override
  String get powerSheetTitle => 'Strömalternativ';

  @override
  String powerRunningGameWarning(String gameTitle) {
    return '$gameTitle körs. Osparat arbete kan gå förlorat.';
  }

  @override
  String get powerActionSleep => 'Viloläge';

  @override
  String powerActionSleepSubtitle(String instanceName) {
    return 'Försätt $instanceName i viloläge';
  }

  @override
  String powerActionSleepSemantics(String instanceName) {
    return 'Försätt $instanceName i viloläge';
  }

  @override
  String get powerActionRestart => 'Starta om';

  @override
  String get powerActionRestartPrompt => 'Starta om…';

  @override
  String powerActionRestartSubtitle(String instanceName) {
    return 'Starta om $instanceName';
  }

  @override
  String powerActionRestartSemantics(String instanceName) {
    return 'Starta om $instanceName';
  }

  @override
  String get powerActionShutdown => 'Stäng av';

  @override
  String get powerActionShutdownPrompt => 'Stäng av…';

  @override
  String powerActionShutdownSubtitle(String instanceName) {
    return 'Stäng av $instanceName';
  }

  @override
  String powerActionShutdownSemantics(String instanceName) {
    return 'Stäng av $instanceName';
  }

  @override
  String powerConfirmRestartTitle(String instanceName) {
    return 'Starta om $instanceName?';
  }

  @override
  String powerConfirmRestartBody(String instanceName) {
    return 'Vill du starta om $instanceName nu? Anslutningen bryts tills datorn har startat igen.';
  }

  @override
  String powerConfirmShutdownTitle(String instanceName) {
    return 'Stänga av $instanceName?';
  }

  @override
  String powerConfirmShutdownBody(String instanceName) {
    return 'Vill du stänga av $instanceName nu? Du kan väcka den senare med Wake-on-LAN.';
  }

  @override
  String devicesWolMacAuto(String macAddress) {
    return 'Wake-on-LAN: $macAddress · Inlärd automatiskt';
  }

  @override
  String devicesWolMacManual(String macAddress) {
    return 'Wake-on-LAN: $macAddress · Manuell';
  }

  @override
  String devicesWolMacSaved(String macAddress) {
    return 'Wake-on-LAN: $macAddress';
  }

  @override
  String devicesWakeMacButtonSemantics(String deviceName) {
    return 'Redigera Wake-on-LAN MAC-adress för $deviceName';
  }

  @override
  String get devicesWolDialogTitle => 'Wake-on-LAN-adress';

  @override
  String devicesWolDialogBody(String deviceName) {
    return 'Caskade lär sig MAC-adressen för $deviceName automatiskt vid anslutning. Ange en adress nedan för att åsidosätta den.';
  }

  @override
  String get devicesWolDialogFieldLabel => 'MAC-adress';

  @override
  String get devicesWolDialogFieldHint => 'aa:bb:cc:dd:ee:ff';

  @override
  String get devicesWolUseAutomatic => 'Använd automatisk';

  @override
  String get devicesWolInvalidMac =>
      'Ange en giltig MAC-adress, till exempel aa:bb:cc:dd:ee:ff.';

  @override
  String get installQueueTitle => 'Installationskö';

  @override
  String installQueueButtonSemantics(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Installationskö, $count begäranden väntar',
      one: 'Installationskö, 1 begäran väntar',
      zero: 'Installationskö',
    );
    return '$_temp0';
  }

  @override
  String get installQueueEmptyTitle => 'Inget väntar på installation';

  @override
  String get installQueueEmptyBody =>
      'Skanna en spel-QR-kod eller lägg till en nedladdningslänk. Om datorn är offline sparar Caskade begäran här och skickar den när datorn är tillbaka.';

  @override
  String get installQueueScanButton => 'Skanna QR-kod…';

  @override
  String get installQueueAddUrlButton => 'Lägg till URL…';

  @override
  String get installQueueClearCompleted => 'Rensa slutförda';

  @override
  String get installQueueClearAll => 'Rensa alla…';

  @override
  String get installQueueClearAllTitle => 'Rensa installationskön?';

  @override
  String get installQueueClearAllBody =>
      'Detta tar bort alla installationsbegäranden som sparats på den här telefonen. Begäranden som redan skickats finns kvar på datorn tills du bekräftar eller avfärdar dem där.';

  @override
  String get installQueueClearAllConfirm => 'Rensa alla';

  @override
  String get installQueueMoreActions => 'Fler åtgärder';

  @override
  String installQueueItemActions(String label) {
    return 'Åtgärder för $label';
  }

  @override
  String get installQueueSendAll => 'Skicka alla';

  @override
  String get installQueueSendNow => 'Skicka nu';

  @override
  String get installQueueChangeDevice => 'Byt enhet…';

  @override
  String get installQueueMoveToTop => 'Flytta överst';

  @override
  String get installQueueRemove => 'Ta bort';

  @override
  String get installQueueUnknownDevice => 'Ej parkopplad enhet';

  @override
  String get installQueueDeviceSelectTitle => 'Välj en enhet';

  @override
  String get installQueueStatusQueued => 'I kö';

  @override
  String get installQueueStatusSending => 'Skickar';

  @override
  String get installQueueStatusSent => 'Skickad';

  @override
  String get installQueueStatusFailed => 'Misslyckades';

  @override
  String installQueueAddedAt(String time) {
    return 'Tillagd $time';
  }

  @override
  String get installQueueErrorUnreachable =>
      'Kunde inte nå datorn. Caskade skickar den när datorn är tillbaka.';

  @override
  String get installQueueErrorNotAccepting =>
      'Datorn tar inte emot installationsbegäranden. Aktivera fjärrstyrning där, logga in med ett konto som får installera spel eller uppdatera Caskade.';

  @override
  String get installQueueErrorDisabled =>
      'Fjärrstyrning är avstängd på datorn.';

  @override
  String get installQueueErrorForbidden =>
      'Kontot som är inloggat på datorn får inte installera spel.';

  @override
  String get installQueueErrorInvalidUrl =>
      'Datorn kan inte installera från den här länken.';

  @override
  String get installQueueErrorUnavailable =>
      'Datorn kunde inte ta emot begäran. Försök igen.';

  @override
  String get installQueueErrorRefused => 'Datorn avvisade begäran.';

  @override
  String get installQueueErrorUnknownDevice =>
      'Den datorn är inte längre parkopplad. Välj en annan enhet.';

  @override
  String installQueueReconnectPrompt(int count, String deviceName) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$deviceName är tillbaka. Skicka dess $count väntande installationer?',
      one: '$deviceName är tillbaka. Skicka dess väntande installation?',
    );
    return '$_temp0';
  }

  @override
  String get installQueueReconnectDismiss => 'Inte nu';

  @override
  String installQueueSentCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Skickade $count installationsbegäranden.',
      one: 'Skickade 1 installationsbegäran.',
      zero: 'Inget skickades.',
    );
    return '$_temp0';
  }

  @override
  String installResultSent(String deviceName) {
    return 'Skickad till $deviceName. Bekräfta installationen där.';
  }

  @override
  String installResultQueuedOffline(String deviceName) {
    return '$deviceName är offline. Sparad i installationskön.';
  }

  @override
  String installResultQueuedNotAccepting(String deviceName) {
    return '$deviceName tar inte emot installationsbegäranden just nu. Sparad i installationskön.';
  }

  @override
  String installResultRefused(String deviceName, String reason) {
    return '$deviceName tog inte emot begäran. $reason';
  }

  @override
  String get installResultDuplicate =>
      'Den länken väntar redan i installationskön.';

  @override
  String get installResultViewQueue => 'Visa kön';

  @override
  String get installConfirmTitle => 'Installera det här spelet?';

  @override
  String get installConfirmBody =>
      'Caskade på datorn ber dig bekräfta innan något laddas ned.';

  @override
  String installConfirmWebSource(String host) {
    return 'Ladda ned från $host';
  }

  @override
  String get installConfirmMagnetSource => 'Magnetlänk';

  @override
  String get installConfirmNameLabel => 'Namn (valfritt)';

  @override
  String get installConfirmTargetHeading => 'Installera på';

  @override
  String installConfirmSend(String deviceName) {
    return 'Skicka till $deviceName';
  }

  @override
  String get installConfirmQueue => 'Lägg i kön';

  @override
  String installConfirmOfflineNote(String deviceName) {
    return '$deviceName är offline. Caskade sparar begäran och skickar den när datorn är tillbaka.';
  }

  @override
  String installConfirmNotAcceptingNote(String deviceName) {
    return '$deviceName tar inte emot installationsbegäranden just nu. Caskade sparar begäran så att du kan skicka den senare.';
  }

  @override
  String get installConfirmNoDevices =>
      'Parkoppla en dator först för att installera spel på den.';

  @override
  String get installUrlDialogTitle => 'Lägg till en nedladdningslänk';

  @override
  String get installUrlDialogBody =>
      'Klistra in en https-, http- eller magnetlänk, eller en caskade://install-länk.';

  @override
  String get installUrlFieldLabel => 'Länk';

  @override
  String get installUrlFieldHint => 'https://…';

  @override
  String get installUrlContinue => 'Fortsätt…';

  @override
  String get installLinkErrorEmpty => 'Ange en länk att installera från.';

  @override
  String get installLinkErrorTooLong => 'Länken är för lång för att skickas.';

  @override
  String get installLinkErrorMalformed => 'Det där ser inte ut som en länk.';

  @override
  String get installLinkErrorLocalPath =>
      'Caskade kan inte installera från en filsökväg. Använd en webb- eller magnetlänk.';

  @override
  String get installLinkErrorInvalidWebUrl =>
      'Webblänken behöver en värd och får inte innehålla användarnamn eller lösenord.';

  @override
  String get installLinkErrorMagnetWithoutHash =>
      'En magnetlänk behöver en BitTorrent-infohash (xt=urn:btih:…).';

  @override
  String get installLinkErrorInvalidDeepLink =>
      'En caskade://install-länk behöver en ?url= med en webb- eller magnetlänk.';

  @override
  String get installLinkErrorUnsupportedScheme =>
      'Caskade kan bara installera från https-, http- och magnetlänkar.';

  @override
  String get installLinkInvalidTitle =>
      'Kan inte installera från den här länken';

  @override
  String get qrScannerInstallTitle => 'Skanna QR-kod';

  @override
  String get qrScannerInstallSubtitle =>
      'Rikta kameran mot en QR-kod för spelinstallation eller en Caskade-parkopplingskod.';

  @override
  String get qrScannerNotInstallNotice =>
      'Den där QR-koden är inte en nedladdningslänk för spel eller en Caskade-parkopplingskod.';

  @override
  String get qrScannerAddUrlInstead => 'Lägg till URL istället…';

  @override
  String get qrScannerAddUrlInsteadSemantics => 'Lägg till URL istället';

  @override
  String get streamToPhone => 'Streama till den här telefonen';

  @override
  String get streamSetUpPrompt => 'Konfigurera streaming…';

  @override
  String get streamSetUpSemantics => 'Konfigurera streaming';

  @override
  String streamSheetIntro(String gameTitle, String instanceName) {
    return 'Moonlight spelar $gameTitle från $instanceName på den här telefonen, via ditt hemnätverk.';
  }

  @override
  String get streamStepGetMoonlight =>
      'Skaffa Moonlight, den kostnadsfria streamingappen.';

  @override
  String get streamMoonlightInstalled => 'Moonlight är installerat.';

  @override
  String get streamActionGetMoonlight => 'Skaffa Moonlight';

  @override
  String streamStepChoosePc(String instanceName) {
    return 'Öppna Moonlight och välj $instanceName.';
  }

  @override
  String get streamActionOpenMoonlight => 'Öppna Moonlight';

  @override
  String get streamStepEnterCode =>
      'Moonlight visar en fyrsiffrig kod. Ange den här.';

  @override
  String streamStepEnterCodeOnHost(String instanceName) {
    return 'Moonlight visar en fyrsiffrig kod. Ange den på $instanceName i Inställningar → Streaming.';
  }

  @override
  String get streamCodeLabel => 'Kod från Moonlight';

  @override
  String streamPaired(String instanceName) {
    return 'Moonlight är parkopplat med $instanceName.';
  }

  @override
  String get streamStepStart => 'Tryck sedan på Streama för att spela.';

  @override
  String streamStepChooseGame(String appName) {
    return 'Välj sedan $appName i Moonlight.';
  }

  @override
  String get streamActionStream => 'Streama';

  @override
  String get streamIosNote =>
      'På iPhone och iPad kan Caskade inte öppna Moonlight åt dig än.';

  @override
  String get streamCouldNotOpen =>
      'Kunde inte öppna Moonlight. Är det installerat?';

  @override
  String get streamCouldNotOpenStore => 'Kunde inte öppna appbutiken.';

  @override
  String get streamPairErrorInvalidCode => 'Koden har fyra siffror.';

  @override
  String streamPairErrorNoRequest(String instanceName) {
    return '$instanceName väntar inte på någon kod. Välj $instanceName i Moonlight först.';
  }

  @override
  String streamPairErrorSeveral(String instanceName) {
    return 'Flera enheter parkopplas med $instanceName. Ange koden på $instanceName i Inställningar → Streaming.';
  }

  @override
  String streamPairErrorNotHosting(String instanceName) {
    return '$instanceName är inte värd för streaming just nu.';
  }

  @override
  String streamPairErrorForbidden(String instanceName) {
    return 'Bara en administratör kan parkoppla Moonlight. Logga in som administratör på $instanceName, eller ange koden där.';
  }

  @override
  String streamPairErrorDisabled(String instanceName) {
    return '$instanceName tar inte emot fjärrstyrningsförfrågningar. Ange koden där istället.';
  }

  @override
  String get streamPairErrorGeneric =>
      'Kunde inte parkoppla Moonlight. Försök igen.';
}
