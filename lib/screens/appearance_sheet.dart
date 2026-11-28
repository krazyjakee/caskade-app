import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../state/appearance_controller.dart';
import '../theme/caskade_theme.dart';
import '../theme/caskade_tokens.dart';
import '../widgets/hud_panel.dart';

/// Opens Caskade's Appearance customisation sheet.
Future<void> showAppearanceSheet(
  BuildContext context, {
  required AppearanceController controller,
  ValueListenable<bool>? demoModeListenable,
  ValueChanged<bool>? onDemoModeChanged,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) => AppearanceSheet(
      controller: controller,
      demoModeListenable: demoModeListenable,
      onDemoModeChanged: onDemoModeChanged,
    ),
  );
}

/// Appearance customisation sheet allowing users to pick a built-in Caskade
/// theme (Nexus, Cobalt, Emerald, Engage), choose a contrast-checked accent
/// colour swatch, and toggle compact density or reduced effects.
class AppearanceSheet extends StatelessWidget {
  const AppearanceSheet({
    required this.controller,
    this.demoModeListenable,
    this.onDemoModeChanged,
    super.key,
  });

  final AppearanceController controller;
  final ValueListenable<bool>? demoModeListenable;
  final ValueChanged<bool>? onDemoModeChanged;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final palette = CaskadePalette.of(context);
        final l10n = l10nOf(context);
        final activePresetPalette = CaskadePalette.forPreset(
          controller.preset,
          highContrast: palette.isHighContrast,
        );
        final accentResult = controller.accentResult;
        final contrastText = l10n.appearanceAccentContrastBadge(
          controller.activeAccentMinContrastFor(palette).toStringAsFixed(1),
        );

        return SafeArea(
          top: false,
          child: DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.82,
            minChildSize: 0.45,
            maxChildSize: 0.94,
            builder: (context, scrollController) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 12, 10),
                    child: Row(
                      children: [
                        ExcludeSemantics(
                          child: Icon(
                            Icons.palette_outlined,
                            size: 20,
                            color: palette.isDark
                                ? palette.accentAlt
                                : palette.accent,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                              l10n.appearanceTitle,
                              style: TextStyle(
                                fontFamily: CaskadeTokens.fontDisplay,
                                color: palette.fg,
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: l10n.actionClose,
                          onPressed: () => Navigator.of(context).pop(),
                          icon: Icon(
                            Icons.close_rounded,
                            color: palette.fgMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Divider(
                    height: 1,
                    color: palette.isHighContrast
                        ? palette.borderStrong
                        : palette.border,
                  ),
                  Expanded(
                    child: ListView(
                      controller: scrollController,
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            l10n.appearanceThemeHeading,
                            style: TextStyle(
                              fontFamily: CaskadeTokens.fontDisplay,
                              color: palette.fg,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l10n.appearanceThemeSubtitle,
                          style: TextStyle(
                            color: palette.fgMuted,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 10),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            const spacing = 10.0;
                            final largeText =
                                MediaQuery.textScalerOf(context).scale(14) >=
                                20;
                            final columns =
                                constraints.maxWidth >= 320 && !largeText
                                ? 2
                                : 1;
                            final cardWidth = columns == 2
                                ? (constraints.maxWidth - spacing) / 2
                                : constraints.maxWidth;
                            return Wrap(
                              spacing: spacing,
                              runSpacing: spacing,
                              children: [
                                for (final preset in CaskadeThemePreset.values)
                                  SizedBox(
                                    width: cardWidth,
                                    child: _ThemePresetCard(
                                      preset: preset,
                                      selected: controller.preset == preset,
                                      onSelect: () =>
                                          controller.setPreset(preset),
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Semantics(
                                header: true,
                                child: Text(
                                  l10n.appearanceAccentHeading,
                                  style: TextStyle(
                                    fontFamily: CaskadeTokens.fontDisplay,
                                    color: palette.fg,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              _ContrastPill(label: contrastText),
                            ],
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l10n.appearanceAccentSubtitle,
                          style: TextStyle(
                            color: palette.fgMuted,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 2,
                          runSpacing: 2,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: _ThemeDefaultAccentChip(
                                accentColor: activePresetPalette.accent,
                                selected: controller.customAccent == null,
                                onTap: () => controller.setCustomAccent(null),
                              ),
                            ),
                            for (final swatch in CaskadeTokens.accentSwatches)
                              _AccentSwatchButton(
                                swatch: swatch,
                                resolvedColor: ensureAccessibleAccent(
                                  swatch.color,
                                  activePresetPalette,
                                ).accent,
                                selected:
                                    controller.customAccent?.toARGB32() ==
                                    swatch.color.toARGB32(),
                                onTap: () =>
                                    controller.setCustomAccent(swatch.color),
                              ),
                          ],
                        ),
                        if (accentResult != null &&
                            accentResult.wasAdjusted) ...[
                          const SizedBox(height: 10),
                          Text(
                            l10n.appearanceAccentAdjustedNote(
                              controller.preset.label,
                            ),
                            style: TextStyle(
                              color: palette.fgMuted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        Semantics(
                          header: true,
                          child: Text(
                            l10n.appearanceLayoutEffectsHeading,
                            style: TextStyle(
                              fontFamily: CaskadeTokens.fontDisplay,
                              color: palette.fg,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        HudPanel(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          child: Column(
                            children: [
                              SwitchListTile.adaptive(
                                contentPadding: EdgeInsets.zero,
                                title: Text(
                                  l10n.appearanceCompactDensityTitle,
                                  style: TextStyle(
                                    color: palette.fg,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                subtitle: Text(
                                  l10n.appearanceCompactDensitySubtitle,
                                  style: TextStyle(
                                    color: palette.fgMuted,
                                    fontSize: 12,
                                  ),
                                ),
                                value: controller.isCompact,
                                onChanged: controller.setCompactDensity,
                              ),
                              Divider(
                                height: 12,
                                color: palette.isHighContrast
                                    ? palette.borderStrong
                                    : palette.border,
                              ),
                              SwitchListTile.adaptive(
                                contentPadding: EdgeInsets.zero,
                                title: Text(
                                  l10n.appearanceReducedEffectsTitle,
                                  style: TextStyle(
                                    color: palette.fg,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                subtitle: Text(
                                  l10n.appearanceReducedEffectsSubtitle,
                                  style: TextStyle(
                                    color: palette.fgMuted,
                                    fontSize: 12,
                                  ),
                                ),
                                value: controller.reduceEffects,
                                onChanged: controller.setReduceEffects,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        Semantics(
                          header: true,
                          child: Text(
                            l10n.appearanceLanguageHeading,
                            style: TextStyle(
                              fontFamily: CaskadeTokens.fontDisplay,
                              color: palette.fg,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l10n.appearanceLanguageSubtitle,
                          style: TextStyle(
                            color: palette.fgMuted,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ChoiceChip(
                              label: Text(l10n.appearanceLanguageSystemDefault),
                              selected: controller.locale == null,
                              showCheckmark: false,
                              onSelected: (_) => controller.setLocale(null),
                            ),
                            ChoiceChip(
                              label: Text(l10n.appearanceLanguageEnglishUk),
                              selected: controller.locale?.languageCode == 'en',
                              showCheckmark: false,
                              onSelected: (_) =>
                                  controller.setLocale(const Locale('en')),
                            ),
                            ChoiceChip(
                              label: Text(l10n.appearanceLanguageSwedish),
                              selected: controller.locale?.languageCode == 'sv',
                              showCheckmark: false,
                              onSelected: (_) =>
                                  controller.setLocale(const Locale('sv')),
                            ),
                          ],
                        ),
                        if (demoModeListenable != null &&
                            onDemoModeChanged != null) ...[
                          const SizedBox(height: 16),
                          Semantics(
                            header: true,
                            child: Text(
                              l10n.appearancePreviewHeading,
                              style: TextStyle(
                                fontFamily: CaskadeTokens.fontDisplay,
                                color: palette.fg,
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          HudPanel(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 6,
                            ),
                            child: ValueListenableBuilder<bool>(
                              valueListenable: demoModeListenable!,
                              builder: (context, demoEnabled, _) {
                                return SwitchListTile.adaptive(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(
                                    l10n.appearanceDemoModeTitle,
                                    style: TextStyle(
                                      color: palette.fg,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  subtitle: Text(
                                    l10n.appearanceDemoModeSubtitle,
                                    style: TextStyle(
                                      color: palette.fgMuted,
                                      fontSize: 12,
                                    ),
                                  ),
                                  value: demoEnabled,
                                  onChanged: onDemoModeChanged,
                                );
                              },
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}

class _ThemePresetCard extends StatelessWidget {
  const _ThemePresetCard({
    required this.preset,
    required this.selected,
    required this.onSelect,
  });

  final CaskadeThemePreset preset;
  final bool selected;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final activePalette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    final preview = CaskadePalette.forPreset(
      preset,
      highContrast: activePalette.isHighContrast,
    );
    final borderColor = selected
        ? (activePalette.isDark
              ? activePalette.accentAlt
              : activePalette.accent)
        : activePalette.borderStrong;
    final toneLabel = preset.isLight
        ? l10n.appearanceToneLight
        : l10n.appearanceToneDark;
    final description = preset.localizedDescription(l10n);

    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: l10n.appearanceThemeSemantics(preset.label),
      value: '$toneLabel. $description',
      excludeSemantics: true,
      onTap: onSelect,
      child: Material(
        color: activePalette.surfaceRaised,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(activePalette.radiusPanel),
          side: BorderSide(
            color: borderColor,
            width: selected ? 2.0 : (activePalette.isHighContrast ? 1.5 : 1.0),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onSelect,
          hoverColor: activePalette.surfaceHover,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Mini colour preview strip rendered strictly from preset tokens.
                ExcludeSemantics(
                  child: Container(
                    height: 36,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: preview.surfaceBase,
                      borderRadius: BorderRadius.circular(
                        preview.radiusCard.clamp(2.0, 10.0),
                      ),
                      border: Border.all(color: preview.borderStrong),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Container(
                            height: 16,
                            decoration: BoxDecoration(
                              color: preview.surfaceRaisedSolid,
                              borderRadius: BorderRadius.circular(
                                preview.radiusCard.clamp(2.0, 6.0),
                              ),
                              border: Border.all(color: preview.border),
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 5),
                            alignment: Alignment.centerLeft,
                            child: Container(
                              width: 24,
                              height: 4,
                              decoration: BoxDecoration(
                                color: preview.fg,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            color: preview.accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: preview.accentAlt,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        preset.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: CaskadeTokens.fontDisplay,
                          color: activePalette.fg,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (selected)
                      ExcludeSemantics(
                        child: Icon(
                          Icons.check_circle_rounded,
                          size: 16,
                          color: activePalette.isDark
                              ? activePalette.accentAlt
                              : activePalette.accent,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ExcludeSemantics(
                      child: Icon(
                        preset.isLight
                            ? Icons.light_mode_outlined
                            : Icons.dark_mode_outlined,
                        size: 12,
                        color: activePalette.fgSubtle,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        toneLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: CaskadeTheme.monoBadgeStyle.copyWith(
                          fontSize: 10,
                          color: activePalette.fgSubtle,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: activePalette.fgMuted,
                    fontSize: 11,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ThemeDefaultAccentChip extends StatelessWidget {
  const _ThemeDefaultAccentChip({
    required this.accentColor,
    required this.selected,
    required this.onTap,
  });

  final Color accentColor;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    return ChoiceChip(
      label: Text(l10n.appearanceAccentThemeDefault),
      selected: selected,
      showCheckmark: false,
      avatar: ExcludeSemantics(
        child: Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: accentColor,
            shape: BoxShape.circle,
            border: Border.all(color: palette.borderStrong),
          ),
        ),
      ),
      onSelected: (_) => onTap(),
    );
  }
}

class _AccentSwatchButton extends StatelessWidget {
  const _AccentSwatchButton({
    required this.swatch,
    required this.resolvedColor,
    required this.selected,
    required this.onTap,
  });

  final CaskadeAccentSwatch swatch;
  final Color resolvedColor;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    final swatchLabel = swatch.localizedLabel(l10n);
    final checkColor = accessibleForegroundFor(resolvedColor);

    return Tooltip(
      message: swatchLabel,
      child: Semantics(
        container: true,
        button: true,
        selected: selected,
        label: l10n.appearanceAccentSwatchSemantics(swatchLabel),
        excludeSemantics: true,
        onTap: onTap,
        child: SizedBox(
          width: kMinInteractiveDimension,
          height: kMinInteractiveDimension,
          child: InkWell(
            onTap: onTap,
            customBorder: const CircleBorder(),
            child: Center(
              child: Container(
                width: 38,
                height: 38,
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? palette.fg : palette.borderStrong,
                    width: selected ? 2 : (palette.isHighContrast ? 1.5 : 1),
                  ),
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: resolvedColor,
                    shape: BoxShape.circle,
                  ),
                  child: selected
                      ? ExcludeSemantics(
                          child: Icon(
                            Icons.check_rounded,
                            size: 18,
                            color: checkColor,
                          ),
                        )
                      : null,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ContrastPill extends StatelessWidget {
  const _ContrastPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final tone = palette.statusInstalled;
    return Semantics(
      container: true,
      label: label,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: palette.isHighContrast
              ? palette.surfaceOverlay
              : tone.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(palette.radiusControl),
          border: Border.all(
            color: palette.isHighContrast ? tone : tone.withValues(alpha: 0.38),
            width: palette.isHighContrast ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(
              child: Icon(Icons.contrast_rounded, size: 12, color: tone),
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: CaskadeTheme.monoBadgeStyle.copyWith(color: tone),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
