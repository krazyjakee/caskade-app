import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../theme/caskade_tokens.dart';

/// Optional persistence hook invoked whenever [AppearanceSettings] change.
typedef AppearancePersistCallback =
    FutureOr<void> Function(AppearanceSettings settings);

/// Immutable snapshot of user-selected Appearance customisation.
@immutable
class AppearanceSettings {
  const AppearanceSettings({
    this.preset = CaskadeThemePreset.nexus,
    this.customAccent,
    this.density = CaskadeDensity.comfortable,
    this.reduceEffects = false,
    this.locale,
  });

  final CaskadeThemePreset preset;
  final Color? customAccent;
  final CaskadeDensity density;
  final bool reduceEffects;

  /// Explicit in-app language override (`Locale('en')` or `Locale('sv')`), or
  /// `null` to follow the operating system locale.
  final Locale? locale;

  bool get isCompact => density == CaskadeDensity.compact;

  /// Sentinel-backed copy helper supporting explicit `clearCustomAccent: true`
  /// and `clearLocale: true`.
  AppearanceSettings copyWith({
    CaskadeThemePreset? preset,
    Color? customAccent,
    bool clearCustomAccent = false,
    CaskadeDensity? density,
    bool? reduceEffects,
    Locale? locale,
    bool clearLocale = false,
  }) {
    return AppearanceSettings(
      preset: preset ?? this.preset,
      customAccent: clearCustomAccent
          ? null
          : (customAccent ?? this.customAccent),
      density: density ?? this.density,
      reduceEffects: reduceEffects ?? this.reduceEffects,
      locale: clearLocale ? null : (locale ?? this.locale),
    );
  }

  /// Serialises these settings to a JSON-compatible map for local storage.
  Map<String, Object?> toJson() {
    return <String, Object?>{
      'preset': preset.id,
      'customAccent': customAccent?.toARGB32(),
      'density': density.name,
      'reduceEffects': reduceEffects,
      'locale': locale?.languageCode,
    };
  }

  /// Deserialises settings from a JSON map, falling back safely to defaults
  /// for unknown or missing fields.
  factory AppearanceSettings.fromJson(Map<String, Object?> json) {
    final rawPreset = json['preset'];
    final preset = CaskadeThemePreset.values.firstWhere(
      (candidate) => candidate.id == rawPreset || candidate.name == rawPreset,
      orElse: () => CaskadeThemePreset.nexus,
    );
    final rawAccent = json['customAccent'];
    final customAccent = rawAccent is int ? Color(rawAccent) : null;
    final rawDensity = json['density'];
    final density = CaskadeDensity.values.firstWhere(
      (candidate) => candidate.name == rawDensity,
      orElse: () => CaskadeDensity.comfortable,
    );
    final reduceEffects = json['reduceEffects'] == true;
    final rawLocale = json['locale'];
    final locale = switch (rawLocale) {
      'en' => const Locale('en'),
      'sv' => const Locale('sv'),
      _ => null,
    };
    return AppearanceSettings(
      preset: preset,
      customAccent: customAccent,
      density: density,
      reduceEffects: reduceEffects,
      locale: locale,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is AppearanceSettings &&
            preset == other.preset &&
            customAccent == other.customAccent &&
            density == other.density &&
            reduceEffects == other.reduceEffects &&
            locale == other.locale);
  }

  @override
  int get hashCode =>
      Object.hash(preset, customAccent, density, reduceEffects, locale);
}

/// Manages active Caskade theme preset, custom accent colour, interface
/// density, and reduced-effects preference.
class AppearanceController extends ChangeNotifier {
  AppearanceController({
    AppearanceSettings initial = const AppearanceSettings(),
    AppearancePersistCallback? onPersist,
  }) : _settings = initial,
       _onPersist = onPersist {
    _recomputePalette();
  }

  AppearanceSettings _settings;
  final AppearancePersistCallback? _onPersist;
  late CaskadePalette _palette;
  late CaskadePalette _highContrastPalette;
  CaskadeAccentResult? _accentResult;

  AppearanceSettings get settings => _settings;
  CaskadeThemePreset get preset => _settings.preset;
  Color? get customAccent => _settings.customAccent;
  CaskadeDensity get density => _settings.density;
  bool get isCompact => _settings.isCompact;
  bool get reduceEffects => _settings.reduceEffects;
  Locale? get locale => _settings.locale;

  /// Active theme palette resolved with contrast-checked accent and toggles.
  CaskadePalette get palette => _palette;

  /// High-contrast counterpart of [palette] activated automatically when OS
  /// high contrast (`MediaQuery.highContrastOf`) is enabled.
  CaskadePalette get highContrastPalette => _highContrastPalette;

  /// Contrast validation details for [customAccent], or `null` when using the
  /// theme preset's default accent.
  CaskadeAccentResult? get accentResult => _accentResult;

  /// Minimum WCAG 2.1 contrast ratio of the active accent against both
  /// `surfaceBase` and `surfaceRaisedSolid`.
  double get activeAccentMinContrast => activeAccentMinContrastFor(_palette);

  /// Minimum WCAG 2.1 contrast ratio of [targetPalette]'s accent against both
  /// `surfaceBase` and `surfaceRaisedSolid`.
  double activeAccentMinContrastFor(CaskadePalette targetPalette) {
    final base = targetPalette.surfaceBase.withValues(alpha: 1.0);
    final raised = targetPalette.surfaceRaisedSolid.withValues(alpha: 1.0);
    final onBase = contrastRatio(targetPalette.accent, base);
    final onRaised = contrastRatio(targetPalette.accent, raised);
    return onBase < onRaised ? onBase : onRaised;
  }

  void setPreset(CaskadeThemePreset preset) {
    if (_settings.preset == preset) return;
    _update(_settings.copyWith(preset: preset));
  }

  void setCustomAccent(Color? color) {
    if (_settings.customAccent == color) return;
    if (color == null) {
      _update(_settings.copyWith(clearCustomAccent: true));
    } else {
      _update(_settings.copyWith(customAccent: color.withValues(alpha: 1.0)));
    }
  }

  void setDensity(CaskadeDensity density) {
    if (_settings.density == density) return;
    _update(_settings.copyWith(density: density));
  }

  void setCompactDensity(bool compact) {
    setDensity(compact ? CaskadeDensity.compact : CaskadeDensity.comfortable);
  }

  void setReduceEffects(bool reduceEffects) {
    if (_settings.reduceEffects == reduceEffects) return;
    _update(_settings.copyWith(reduceEffects: reduceEffects));
  }

  /// Updates the in-app display language (`Locale('en')`, `Locale('sv')`, or
  /// `null` to follow the operating system locale).
  void setLocale(Locale? locale) {
    final normalized = switch (locale?.languageCode) {
      'en' => const Locale('en'),
      'sv' => const Locale('sv'),
      _ => null,
    };
    if (_settings.locale == normalized) return;
    if (normalized == null) {
      _update(_settings.copyWith(clearLocale: true));
    } else {
      _update(_settings.copyWith(locale: normalized));
    }
  }

  void resetToDefaults() {
    const defaults = AppearanceSettings();
    if (_settings == defaults) return;
    _update(defaults);
  }

  void _update(AppearanceSettings next) {
    _settings = next;
    _recomputePalette();
    notifyListeners();
    final persist = _onPersist;
    if (persist != null) {
      final result = persist(_settings);
      if (result is Future<void>) {
        unawaited(result);
      }
    }
  }

  void _recomputePalette() {
    final base = CaskadePalette.forPreset(_settings.preset);
    final custom = _settings.customAccent;
    _highContrastPalette = CaskadePalette.resolve(
      preset: _settings.preset,
      customAccent: custom,
      density: _settings.density,
      reduceEffects: _settings.reduceEffects,
      highContrast: true,
    );
    if (custom == null) {
      _accentResult = null;
      _palette = base.copyWith(
        isCompact: _settings.isCompact,
        reduceEffects: _settings.reduceEffects,
      );
      return;
    }
    final derived = ensureAccessibleAccent(custom, base);
    _accentResult = derived;
    _palette = base.copyWith(
      accent: derived.accent,
      accentStrong: derived.accentStrong,
      accentFg: derived.accentFg,
      glow: _settings.reduceEffects ? Colors.transparent : derived.glow,
      isCompact: _settings.isCompact,
      reduceEffects: _settings.reduceEffects,
    );
  }
}
