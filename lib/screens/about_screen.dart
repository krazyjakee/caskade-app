import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/legal_notices.dart';
import '../l10n/l10n.dart';
import '../theme/caskade_tokens.dart';
import '../theme/nexus_backdrop.dart';
import '../widgets/hud_panel.dart';

/// Displays app version, build number, zero-telemetry Privacy Policy, MIT
/// licence, and searchable third-party notices for Dart packages, Rust crates,
/// and bundled fonts.
class AboutScreen extends StatefulWidget {
  const AboutScreen({this.loader, super.key});

  /// Injectable loader for tests. Defaults to [loadBundledLegalNotices].
  final LegalNoticesLoader? loader;

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _expandedKeys = <String>{};

  LegalNoticesBundle? _bundle;
  String? _loadError;
  NoticeEcosystem? _selectedEcosystem;
  String _query = '';

  @override
  void initState() {
    super.initState();
    unawaited(_loadNotices());
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadNotices() async {
    try {
      final loader = widget.loader ?? loadBundledLegalNotices;
      final bundle = await loader();
      if (!mounted) return;
      setState(() {
        _bundle = bundle;
        _loadError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = '$error';
      });
    }
  }

  List<NoticePackageEntry> _filteredEntries(LegalNoticesBundle bundle) {
    final trimmed = _query.trim().toLowerCase();
    return bundle.allPackages
        .where((entry) {
          if (_selectedEcosystem != null &&
              entry.package.ecosystem != _selectedEcosystem) {
            return false;
          }
          if (trimmed.isEmpty) return true;
          return entry.package.name.toLowerCase().contains(trimmed) ||
              entry.license.toLowerCase().contains(trimmed) ||
              entry.package.repository.toLowerCase().contains(trimmed);
        })
        .toList(growable: false);
  }

  void _toggleExpanded(String key) {
    setState(() {
      if (!_expandedKeys.add(key)) {
        _expandedKeys.remove(key);
      }
    });
  }

  Future<void> _openPrivacyPolicySheet(BuildContext context, AppLegalInfo app) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        final palette = CaskadePalette.of(sheetContext);
        final l10n = l10nOf(sheetContext);
        return _DocumentSheet(
          title: l10n.aboutPrivacyPolicyHeading,
          subtitle: app.privacyPolicyUrl.isEmpty
              ? l10n.aboutPrivacyPolicySubtitleFallback
              : app.privacyPolicyUrl,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final section in localizedPrivacyPolicySections(l10n)) ...[
                Semantics(
                  header: true,
                  child: Text(
                    section.heading,
                    style: TextStyle(
                      color: palette.fg,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  section.body,
                  style: TextStyle(
                    color: palette.fgMuted,
                    fontSize: 13,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ],
          ),
        );
      },
    );
  }

  Future<void> _openMitLicenceSheet(BuildContext context, AppLegalInfo app) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        final palette = CaskadePalette.of(sheetContext);
        final l10n = l10nOf(sheetContext);
        return _DocumentSheet(
          title: l10n.aboutSpdxLicenceLabel(app.license),
          subtitle: app.name,
          child: SelectableText(
            app.licenseText,
            style: TextStyle(color: palette.fg, fontSize: 13, height: 1.5),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = l10nOf(context);
    return NexusBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: Text(l10n.aboutTitle)),
        body: _buildBody(context),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    final error = _loadError;
    if (error != null) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Semantics(
            liveRegion: true,
            container: true,
            child: HudPanel(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ExcludeSemantics(
                    child: Icon(
                      Icons.error_outline_rounded,
                      color: palette.danger,
                      size: 28,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    l10n.aboutLoadError(error),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: palette.fg, fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _loadNotices,
                    child: Text(l10n.actionTryAgain),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final bundle = _bundle;
    if (bundle == null) {
      return Center(
        child: CircularProgressIndicator(semanticsLabel: l10n.semanticsLoading),
      );
    }

    final entries = _filteredEntries(bundle);
    final dartCount = bundle.countForEcosystem(NoticeEcosystem.dart);
    final rustCount = bundle.countForEcosystem(NoticeEcosystem.rust);
    final fontCount = bundle.countForEcosystem(NoticeEcosystem.font);
    final horizontalPad = palette.isCompact ? 12.0 : 16.0;

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(horizontalPad, 8, horizontalPad, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _AppIdentityPanel(app: bundle.app),
                SizedBox(height: palette.sectionSpacing),
                _PrivacySummaryPanel(
                  onOpenFullPolicy: () =>
                      _openPrivacyPolicySheet(context, bundle.app),
                ),
                SizedBox(height: palette.sectionSpacing),
                _AppLicencePanel(
                  app: bundle.app,
                  onOpenLicence: () =>
                      _openMitLicenceSheet(context, bundle.app),
                ),
                SizedBox(height: palette.isCompact ? 16 : 22),
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          l10n.aboutThirdPartyLicencesHeading,
                          style: TextStyle(
                            fontFamily: CaskadeTokens.fontDisplay,
                            color: palette.fg,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Text(
                        l10n.aboutLicencesCountOfTotal(
                          entries.length,
                          bundle.allPackages.length,
                        ),
                        style: TextStyle(color: palette.fgMuted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _searchController,
                  onChanged: (value) => setState(() => _query = value),
                  style: TextStyle(color: palette.fg, fontSize: 14),
                  decoration: InputDecoration(
                    hintText: l10n.aboutSearchLicencesHint,
                    prefixIcon: ExcludeSemantics(
                      child: Icon(
                        Icons.search_rounded,
                        color: palette.fgMuted,
                        size: 20,
                      ),
                    ),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: l10n.tooltipClearSearch,
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _query = '');
                            },
                            icon: Icon(
                              Icons.close_rounded,
                              color: palette.fgMuted,
                              size: 18,
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      label: Text(
                        l10n.aboutFilterAll(bundle.allPackages.length),
                      ),
                      selected: _selectedEcosystem == null,
                      onSelected: (_) =>
                          setState(() => _selectedEcosystem = null),
                    ),
                    ChoiceChip(
                      label: Text(l10n.aboutFilterDart(dartCount)),
                      selected: _selectedEcosystem == NoticeEcosystem.dart,
                      onSelected: (_) => setState(
                        () => _selectedEcosystem = NoticeEcosystem.dart,
                      ),
                    ),
                    ChoiceChip(
                      label: Text(l10n.aboutFilterRust(rustCount)),
                      selected: _selectedEcosystem == NoticeEcosystem.rust,
                      onSelected: (_) => setState(
                        () => _selectedEcosystem = NoticeEcosystem.rust,
                      ),
                    ),
                    ChoiceChip(
                      label: Text(l10n.aboutFilterFonts(fontCount)),
                      selected: _selectedEcosystem == NoticeEcosystem.font,
                      onSelected: (_) => setState(
                        () => _selectedEcosystem = NoticeEcosystem.font,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
        if (entries.isEmpty)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(horizontalPad, 0, horizontalPad, 28),
            sliver: SliverToBoxAdapter(
              child: HudPanel(
                child: Text(
                  _selectedEcosystem == NoticeEcosystem.font &&
                          _query.trim().isEmpty &&
                          fontCount == 0
                      ? l10n.aboutNoBundledFonts
                      : l10n.aboutNoMatchingLicences,
                  style: TextStyle(color: palette.fgMuted, fontSize: 13),
                ),
              ),
            ),
          )
        else
          SliverPadding(
            padding: EdgeInsets.fromLTRB(horizontalPad, 0, horizontalPad, 28),
            sliver: SliverList.separated(
              itemCount: entries.length,
              separatorBuilder: (context, index) =>
                  SizedBox(height: palette.listItemSpacing),
              itemBuilder: (context, index) {
                final entry = entries[index];
                final expanded = _expandedKeys.contains(entry.key);
                return _ThirdPartyNoticeCard(
                  entry: entry,
                  expanded: expanded,
                  licenseTexts: expanded
                      ? bundle.licenseTextsFor(entry.license)
                      : const <LicenseTermText>[],
                  onToggle: () => _toggleExpanded(entry.key),
                );
              },
            ),
          ),
      ],
    );
  }
}

class _AppIdentityPanel extends StatelessWidget {
  const _AppIdentityPanel({required this.app});

  final AppLegalInfo app;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    return HudPanel(
      highlighted: true,
      showCorners: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              app.name,
              style: TextStyle(
                fontFamily: CaskadeTokens.fontDisplay,
                color: palette.fg,
                fontSize: 20,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.2,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.aboutTagline,
            style: TextStyle(color: palette.fgMuted, fontSize: 13),
          ),
          const SizedBox(height: 10),
          Text(
            app.localizedFormattedVersion(l10n),
            style: TextStyle(
              color: palette.accentAlt,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _StatusPill(
                icon: Icons.verified_user_outlined,
                label: l10n.aboutNoTelemetryBadge,
                color: palette.statusInstalled,
              ),
              _StatusPill(
                icon: Icons.gavel_rounded,
                label: l10n.aboutSpdxLicenceLabel(app.license),
                color: palette.accentAlt,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PrivacySummaryPanel extends StatelessWidget {
  const _PrivacySummaryPanel({required this.onOpenFullPolicy});

  final VoidCallback onOpenFullPolicy;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    return HudPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ExcludeSemantics(
                child: Icon(
                  Icons.shield_outlined,
                  color: palette.statusInstalled,
                  size: 20,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    l10n.aboutPrivacyPolicyHeading,
                    style: TextStyle(
                      color: palette.fg,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            l10n.aboutPrivacyPolicySummary,
            style: TextStyle(
              color: palette.fgMuted,
              fontSize: 13,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 12),
          Semantics(
            container: true,
            label: l10n.aboutReadFullPrivacyPolicySemantics,
            button: true,
            excludeSemantics: true,
            onTap: onOpenFullPolicy,
            child: OutlinedButton.icon(
              onPressed: onOpenFullPolicy,
              icon: const ExcludeSemantics(
                child: Icon(Icons.article_outlined, size: 17),
              ),
              label: Text(l10n.aboutReadFullPrivacyPolicy),
            ),
          ),
        ],
      ),
    );
  }
}

class _AppLicencePanel extends StatelessWidget {
  const _AppLicencePanel({required this.app, required this.onOpenLicence});

  final AppLegalInfo app;
  final VoidCallback onOpenLicence;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    return HudPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ExcludeSemantics(
                child: Icon(
                  Icons.description_outlined,
                  color: palette.accentAlt,
                  size: 20,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    l10n.aboutLicenceHeading,
                    style: TextStyle(
                      color: palette.fg,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            l10n.aboutLicenceDescription(app.name, app.license),
            style: TextStyle(
              color: palette.fgMuted,
              fontSize: 13,
              height: 1.45,
            ),
          ),
          if (app.repository.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              app.repository,
              style: TextStyle(color: palette.fgSubtle, fontSize: 12),
            ),
          ],
          const SizedBox(height: 12),
          Semantics(
            container: true,
            label: l10n.aboutViewSpdxLicenceSemantics(app.license),
            button: true,
            excludeSemantics: true,
            onTap: onOpenLicence,
            child: OutlinedButton.icon(
              onPressed: onOpenLicence,
              icon: const ExcludeSemantics(
                child: Icon(Icons.gavel_rounded, size: 17),
              ),
              label: Text(l10n.aboutViewSpdxLicence(app.license)),
            ),
          ),
        ],
      ),
    );
  }
}

class _ThirdPartyNoticeCard extends StatelessWidget {
  const _ThirdPartyNoticeCard({
    required this.entry,
    required this.expanded,
    required this.licenseTexts,
    required this.onToggle,
  });

  final NoticePackageEntry entry;
  final bool expanded;
  final List<LicenseTermText> licenseTexts;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    final stackTight = MediaQuery.textScalerOf(context).scale(14) >= 19;
    final pkg = entry.package;
    final title = pkg.version.isEmpty ? pkg.name : '${pkg.name} ${pkg.version}';
    final ecosystemPill = _StatusPill(
      icon: _ecosystemIcon(pkg.ecosystem),
      label: pkg.ecosystem.localizedBadgeLabel(l10n),
      color: _ecosystemColor(pkg.ecosystem, palette),
    );

    return HudPanel(
      padding: EdgeInsets.zero,
      highlighted: expanded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            button: true,
            expanded: expanded,
            child: MergeSemantics(
              child: InkWell(
                onTap: onToggle,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  style: TextStyle(
                                    color: palette.fg,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  entry.license,
                                  style: TextStyle(
                                    color: palette.fgMuted,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (!stackTight) ...[
                            const SizedBox(width: 8),
                            ecosystemPill,
                          ],
                          const SizedBox(width: 6),
                          ExcludeSemantics(
                            child: Icon(
                              expanded
                                  ? Icons.expand_less_rounded
                                  : Icons.expand_more_rounded,
                              color: palette.fgMuted,
                              size: 20,
                            ),
                          ),
                        ],
                      ),
                      if (stackTight) ...[
                        const SizedBox(height: 6),
                        ecosystemPill,
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (expanded) ...[
            Divider(
              height: 1,
              color: palette.isHighContrast
                  ? palette.borderStrong
                  : palette.border,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (pkg.copyright.isNotEmpty) ...[
                    for (final line in pkg.copyright)
                      Text(
                        line,
                        style: TextStyle(
                          color: palette.fg,
                          fontSize: 12,
                          height: 1.4,
                        ),
                      ),
                    const SizedBox(height: 8),
                  ],
                  if (pkg.repository.isNotEmpty) ...[
                    Text(
                      pkg.repository,
                      style: TextStyle(color: palette.accentAlt, fontSize: 12),
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (pkg.notice != null) ...[
                    Text(
                      pkg.notice!,
                      style: TextStyle(
                        color: palette.fgMuted,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  for (final item in licenseTexts) ...[
                    Text(
                      item.term,
                      style: TextStyle(
                        color: palette.fg,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: palette.surfaceOverlay,
                        borderRadius: BorderRadius.circular(
                          palette.radiusInput,
                        ),
                        border: Border.all(
                          color: palette.isHighContrast
                              ? palette.borderStrong
                              : palette.border,
                          width: palette.isHighContrast ? 1.5 : 1.0,
                        ),
                      ),
                      child: SelectableText(
                        item.text,
                        style: TextStyle(
                          color: palette.fgMuted,
                          fontSize: 11,
                          height: 1.45,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    return Semantics(
      container: true,
      label: label,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: palette.isHighContrast
              ? palette.surfaceOverlay
              : color.withValues(alpha: palette.isDark ? 0.14 : 0.12),
          borderRadius: BorderRadius.circular(palette.radiusControl),
          border: Border.all(
            color: palette.isHighContrast
                ? color
                : color.withValues(alpha: 0.4),
            width: palette.isHighContrast ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(child: Icon(icon, size: 13, color: color)),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DocumentSheet extends StatelessWidget {
  const _DocumentSheet({
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    return SafeArea(
      top: false,
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        minChildSize: 0.45,
        maxChildSize: 0.94,
        builder: (context, scrollController) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 12, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              title,
                              style: TextStyle(
                                fontFamily: CaskadeTokens.fontDisplay,
                                color: palette.fg,
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (subtitle.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              subtitle,
                              style: TextStyle(
                                color: palette.fgMuted,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: l10n.actionClose,
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(Icons.close_rounded, color: palette.fgMuted),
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
                child: SingleChildScrollView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                  child: child,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

IconData _ecosystemIcon(NoticeEcosystem ecosystem) {
  return switch (ecosystem) {
    NoticeEcosystem.dart => Icons.flutter_dash_rounded,
    NoticeEcosystem.rust => Icons.memory_rounded,
    NoticeEcosystem.font => Icons.font_download_outlined,
    NoticeEcosystem.other => Icons.extension_outlined,
  };
}

Color _ecosystemColor(NoticeEcosystem ecosystem, CaskadePalette palette) {
  return switch (ecosystem) {
    NoticeEcosystem.dart => palette.accentAlt,
    NoticeEcosystem.rust => palette.statusAvailable,
    NoticeEcosystem.font => palette.statusEmulated,
    NoticeEcosystem.other => palette.fgMuted,
  };
}
