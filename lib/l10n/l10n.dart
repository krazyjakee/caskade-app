import 'package:material_ui/material_ui.dart';

import '../data/legal_notices.dart';
import '../models/device.dart';
import '../models/game.dart';
import '../models/install_request.dart';
import '../models/remote_command.dart';
import '../theme/caskade_tokens.dart';
import 'generated/app_localizations.dart';
import 'generated/app_localizations_en.dart';

export 'generated/app_localizations.dart';
export 'generated/app_localizations_en.dart';
export 'generated/app_localizations_sv.dart';

final AppLocalizations _fallbackEn = AppLocalizationsEn();

/// Combined localization delegates for `package:material_ui`'s [MaterialApp],
/// pairing Caskade's generated [AppLocalizations.delegate] with `material_ui`'s
/// [GlobalMaterialLocalizations.delegates] (Material, Cupertino, and Widgets).
const List<LocalizationsDelegate<dynamic>> caskadeLocalizationsDelegates =
    <LocalizationsDelegate<dynamic>>[
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ];

/// Returns the active [AppLocalizations] for [context], falling back safely to
/// British English ([AppLocalizationsEn]) when a widget is hosted inside an
/// isolated test `MaterialApp` without localization delegates.
AppLocalizations l10nOf(BuildContext context) {
  return AppLocalizations.of(context) ?? _fallbackEn;
}

extension GameStatusL10n on GameStatus {
  String localizedLabel(AppLocalizations l10n) {
    return switch (this) {
      GameStatus.installed => l10n.gameStatusInstalled,
      GameStatus.available => l10n.gameStatusAvailable,
      GameStatus.emulated => l10n.gameStatusEmulated,
      GameStatus.missing => l10n.gameStatusMissing,
    };
  }
}

extension LibraryFilterL10n on LibraryFilter {
  String localizedLabel(AppLocalizations l10n) {
    return switch (this) {
      LibraryFilter.all => l10n.libraryFilterAll,
      LibraryFilter.installed => l10n.libraryFilterInstalled,
      LibraryFilter.recentlyPlayed => l10n.libraryFilterRecentlyPlayed,
      LibraryFilter.emulated => l10n.libraryFilterEmulated,
      LibraryFilter.favourites => l10n.libraryFilterFavourites,
    };
  }
}

extension LibrarySortL10n on LibrarySort {
  String localizedLabel(AppLocalizations l10n) {
    return switch (this) {
      LibrarySort.recentlyPlayed => l10n.librarySortRecentlyPlayed,
      LibrarySort.title => l10n.librarySortTitle,
      LibrarySort.playtime => l10n.librarySortPlaytime,
    };
  }
}

extension LinkQualityL10n on LinkQuality {
  String localizedLabel(AppLocalizations l10n) {
    return switch (this) {
      LinkQuality.lan => l10n.linkQualityLan,
      LinkQuality.direct => l10n.linkQualityDirect,
      LinkQuality.relay => l10n.linkQualityRelay,
      LinkQuality.reconnecting => l10n.linkQualityReconnecting,
      LinkQuality.offline => l10n.linkQualityOffline,
    };
  }
}

extension DeviceKindL10n on DeviceKind {
  String localizedLabel(AppLocalizations l10n) {
    return switch (this) {
      DeviceKind.desktop => l10n.deviceKindDesktop,
      DeviceKind.laptop => l10n.deviceKindLaptop,
      DeviceKind.handheld => l10n.deviceKindHandheld,
      DeviceKind.tv => l10n.deviceKindTv,
    };
  }
}

extension PadActionL10n on PadAction {
  String localizedLabel(AppLocalizations l10n) {
    return switch (this) {
      PadAction.navUp => l10n.padActionUp,
      PadAction.navDown => l10n.padActionDown,
      PadAction.navLeft => l10n.padActionLeft,
      PadAction.navRight => l10n.padActionRight,
      PadAction.confirm => l10n.padActionConfirm,
      PadAction.back => l10n.padActionBack,
      PadAction.quickLook => l10n.padActionQuickLook,
      PadAction.search => l10n.padActionSearch,
      PadAction.menu => l10n.padActionMenu,
      PadAction.view => l10n.padActionView,
      PadAction.tabPrev => l10n.padActionTabPrev,
      PadAction.tabNext => l10n.padActionTabNext,
      PadAction.pagePrev => l10n.padActionPagePrev,
      PadAction.pageNext => l10n.padActionPageNext,
      PadAction.guide => l10n.padActionGuide,
    };
  }
}

extension RemoteViewL10n on RemoteView {
  String localizedLabel(AppLocalizations l10n) {
    return switch (this) {
      RemoteView.home => l10n.remoteViewHome,
      RemoteView.library => l10n.remoteViewLibrary,
      RemoteView.collections => l10n.remoteViewCollections,
      RemoteView.store => l10n.remoteViewStore,
      RemoteView.settings => l10n.remoteViewSettings,
    };
  }
}

extension InstallLinkErrorL10n on InstallLinkError {
  String localizedMessage(AppLocalizations l10n) {
    return switch (this) {
      InstallLinkError.empty => l10n.installLinkErrorEmpty,
      InstallLinkError.tooLong => l10n.installLinkErrorTooLong,
      InstallLinkError.malformed => l10n.installLinkErrorMalformed,
      InstallLinkError.localPath => l10n.installLinkErrorLocalPath,
      InstallLinkError.invalidWebUrl => l10n.installLinkErrorInvalidWebUrl,
      InstallLinkError.magnetWithoutHash =>
        l10n.installLinkErrorMagnetWithoutHash,
      InstallLinkError.invalidDeepLink => l10n.installLinkErrorInvalidDeepLink,
      InstallLinkError.unsupportedScheme =>
        l10n.installLinkErrorUnsupportedScheme,
    };
  }
}

extension InstallQueueStatusL10n on InstallQueueStatus {
  String localizedLabel(AppLocalizations l10n) {
    return switch (this) {
      InstallQueueStatus.queued => l10n.installQueueStatusQueued,
      InstallQueueStatus.sending => l10n.installQueueStatusSending,
      InstallQueueStatus.sent => l10n.installQueueStatusSent,
      InstallQueueStatus.failed => l10n.installQueueStatusFailed,
    };
  }
}

/// Explains an [InstallQueueItem.lastError] code (an [InstallQueueError] or
/// a host's [InstallRefusalCode]).
String localizedInstallQueueError(String code, AppLocalizations l10n) {
  return switch (code) {
    InstallQueueError.unreachable => l10n.installQueueErrorUnreachable,
    InstallQueueError.notAccepting => l10n.installQueueErrorNotAccepting,
    InstallQueueError.unknownDevice => l10n.installQueueErrorUnknownDevice,
    'disabled' => l10n.installQueueErrorDisabled,
    'forbidden' => l10n.installQueueErrorForbidden,
    'invalidUrl' => l10n.installQueueErrorInvalidUrl,
    'unavailable' => l10n.installQueueErrorUnavailable,
    _ => l10n.installQueueErrorRefused,
  };
}

extension CaskadeThemePresetL10n on CaskadeThemePreset {
  String localizedDescription(AppLocalizations l10n) {
    return switch (this) {
      CaskadeThemePreset.nexus => l10n.appearanceThemeNexusDescription,
      CaskadeThemePreset.cobalt => l10n.appearanceThemeCobaltDescription,
      CaskadeThemePreset.emerald => l10n.appearanceThemeEmeraldDescription,
      CaskadeThemePreset.engage => l10n.appearanceThemeEngageDescription,
    };
  }
}

extension CaskadeAccentSwatchL10n on CaskadeAccentSwatch {
  String localizedLabel(AppLocalizations l10n) {
    return switch (label) {
      'Indigo' => l10n.swatchIndigo,
      'Cyan' => l10n.swatchCyan,
      'Emerald' => l10n.swatchEmerald,
      'Crimson' => l10n.swatchCrimson,
      'Amber' => l10n.swatchAmber,
      'Violet' => l10n.swatchViolet,
      'Rose' => l10n.swatchRose,
      'Teal' => l10n.swatchTeal,
      _ => label,
    };
  }
}

extension NoticeEcosystemL10n on NoticeEcosystem {
  String localizedBadgeLabel(AppLocalizations l10n) {
    return switch (this) {
      NoticeEcosystem.dart => l10n.aboutBadgeDart,
      NoticeEcosystem.rust => l10n.aboutBadgeRust,
      NoticeEcosystem.font => l10n.aboutBadgeFont,
      NoticeEcosystem.other => l10n.aboutBadgeOther,
    };
  }
}

extension AppLegalInfoL10n on AppLegalInfo {
  String localizedFormattedVersion(AppLocalizations l10n) {
    if (buildNumber.isEmpty) {
      return l10n.aboutVersionOnly(version);
    }
    return l10n.aboutVersionWithBuild(version, buildNumber);
  }
}

/// Returns the localized sections of Caskade Companion's offline privacy policy.
List<PrivacyPolicySection> localizedPrivacyPolicySections(
  AppLocalizations l10n,
) {
  return <PrivacyPolicySection>[
    PrivacyPolicySection(
      heading: l10n.privacySectionZeroTelemetryHeading,
      body: l10n.privacySectionZeroTelemetryBody,
    ),
    PrivacyPolicySection(
      heading: l10n.privacySectionLocalDataHeading,
      body: l10n.privacySectionLocalDataBody,
    ),
    PrivacyPolicySection(
      heading: l10n.privacySectionCommunicationHeading,
      body: l10n.privacySectionCommunicationBody,
    ),
    PrivacyPolicySection(
      heading: l10n.privacySectionPermissionsHeading,
      body: l10n.privacySectionPermissionsBody,
    ),
    PrivacyPolicySection(
      heading: l10n.privacySectionRemovingDataHeading,
      body: l10n.privacySectionRemovingDataBody,
    ),
  ];
}

/// Formats a playtime or session [Duration] using localized labels.
String formatLocalizedGameDuration(
  Duration duration,
  AppLocalizations l10n, {
  String? zeroLabel,
}) {
  if (duration.inSeconds <= 0) return zeroLabel ?? l10n.playtimeNeverPlayed;
  if (duration.inMinutes < 1) return l10n.playtimeUnderOneMinute;
  if (duration.inHours < 1) return l10n.playtimeMinutes(duration.inMinutes);
  final hours = duration.inHours;
  final mins = duration.inMinutes.remainder(60);
  if (mins == 0 || hours >= 10) return l10n.playtimeHours(hours);
  return l10n.playtimeHoursMinutes(hours, mins);
}

const List<String> _monthSelectKeys = <String>[
  'jan',
  'feb',
  'mar',
  'apr',
  'may',
  'jun',
  'jul',
  'aug',
  'sep',
  'oct',
  'nov',
  'dec',
];

/// Formats a recent play session date relative to today using [l10n].
String formatLocalizedRelativeDate(DateTime dateTime, AppLocalizations l10n) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final target = DateTime(dateTime.year, dateTime.month, dateTime.day);
  final days = today.difference(target).inDays;
  if (days <= 0) return l10n.relativeDateToday;
  if (days == 1) return l10n.relativeDateYesterday;
  if (days < 14) return l10n.relativeDateDaysAgo(days);
  return l10n.relativeDateFull(
    dateTime.day,
    _monthSelectKeys[dateTime.month - 1],
    dateTime.year,
  );
}

/// Formats a relative timestamp (used inside "Synced {relativeTime}") using [l10n].
String formatLocalizedRelativeTime(DateTime dateTime, AppLocalizations l10n) {
  final diff = DateTime.now().difference(dateTime);
  if (diff.inMinutes < 1) return l10n.relativeTimeJustNow;
  if (diff.inHours < 1) return l10n.relativeTimeMinutesAgo(diff.inMinutes);
  if (diff.inDays < 1) return l10n.relativeTimeHoursAgo(diff.inHours);
  if (diff.inDays == 1) return l10n.relativeTimeYesterday;
  return l10n.relativeTimeDaysAgo(diff.inDays);
}
