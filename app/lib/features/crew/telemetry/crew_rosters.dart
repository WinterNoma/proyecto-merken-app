import 'package:material_ui/material_ui.dart';

import '../../../design/surface.dart';
import '../../../design/tokens/colors.dart';
import '../../../design/tokens/spacing.dart';
import '../../../design/tokens/typography.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../platform/pulsys_api.dart';
import '../../records/record_format.dart';
import '../crew_action_row.dart';
import 'crew_controller.dart';
import 'crew_labels.dart';
import 'crew_telemetry_controller.dart';

class CrewFeedRoster extends StatelessWidget {
  const CrewFeedRoster({super.key, required this.controller});

  final CrewController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final snapshot = controller.snapshot;
    return _RosterPanel(
      title: l10n.crewFeedSource,
      icon: Icons.sensors_outlined,
      children: [
        OutlinedButton.icon(
          onPressed: controller.canRefresh ? controller.refreshFeed : null,
          icon: const Icon(Icons.refresh),
          label: Text(
            controller.refreshing ? l10n.crewRefreshBusy : l10n.crewRefreshFeed,
          ),
        ),
        if (controller.refreshFailed) CrewNotice(l10n.crewRefreshFailed),
        if (controller.cacheFailed) CrewNotice(l10n.crewCachedFailed),
        if (controller.readingSnapshot) CrewNotice(l10n.crewCachedLoading),
        if (!controller.readingSnapshot && _shouldOfferReload)
          OutlinedButton(
            onPressed: controller.canRefresh ? controller.readCache : null,
            child: Text(l10n.crewReloadCache),
          ),
        if (snapshot != null)
          ..._snapshotWidgets(l10n, snapshot)
        else if (!controller.readingSnapshot && !controller.cacheFailed)
          Text(l10n.crewNoSnapshot),
      ],
    );
  }

  bool get _shouldOfferReload =>
      controller.cacheFailed ||
      controller.refreshFailed ||
      controller.feedback == CrewImportFeedback.previewFailed ||
      controller.feedback == CrewImportFeedback.confirmFailed ||
      controller.feedback == CrewImportFeedback.receiptMissing;

  List<Widget> _snapshotWidgets(
    AppLocalizations l10n,
    GroundSnapshot snapshot,
  ) => [
    Text(
      l10n.crewFeedReceived(utcLabel(snapshot.receivedAtUtc)),
      style: PulsysTypography.caption,
    ),
    Text(
      l10n.crewFeedCounts(snapshot.stored, snapshot.skipped),
      style: PulsysTypography.caption,
    ),
    if (snapshot.members.isEmpty)
      Text(l10n.crewNoFeedMembers)
    else
      _RosterMembers(
        children: [
          for (final member in snapshot.members)
            CrewActionRow(
              label: member.name,
              detail: l10n.crewFeedMemberId(member.key.memberId),
              icon: Icons.person_outline,
              selected: _isSelected(member.key),
              onPressed: controller.phase == null
                  ? () => controller.select(FeedImport(member.key))
                  : null,
            ),
        ],
      ),
  ];

  bool _isSelected(CrewKey key) => switch (controller.selection) {
    FeedImport(:final member) => sameCrewKey(key, member),
    _ => false,
  };
}

class CrewArchiveRoster extends StatelessWidget {
  const CrewArchiveRoster({super.key, required this.controller});

  final CrewController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final selectedId = controller.selectedArchiveMember?.astronautId;
    return _RosterPanel(
      title: l10n.crewArchiveSource,
      icon: Icons.inventory_2_outlined,
      children: [
        if (controller.readingArchive) CrewNotice(l10n.crewArchiveLoading),
        if (controller.archiveFailed) ...[
          CrewNotice(l10n.crewArchiveFailed),
          OutlinedButton(
            onPressed: controller.phase == null ? controller.readArchive : null,
            child: Text(l10n.crewRetry),
          ),
        ],
        if (_archiveEmpty) Text(l10n.crewArchiveEmpty),
        if (controller.archive.isNotEmpty)
          _RosterMembers(
            children: [
              for (final member in controller.archive)
                CrewActionRow(
                  label: member.name,
                  detail: l10n.crewArchiveMemberId(member.astronautId),
                  icon: Icons.person_outline,
                  selected: member.astronautId == selectedId,
                  onPressed: controller.phase == null
                      ? () =>
                            controller.select(ArchiveImport(member.astronautId))
                      : null,
                ),
            ],
          ),
      ],
    );
  }

  bool get _archiveEmpty =>
      !controller.readingArchive &&
      !controller.archiveFailed &&
      controller.archive.isEmpty;
}

class _RosterPanel extends StatelessWidget {
  const _RosterPanel({
    required this.title,
    required this.icon,
    required this.children,
  });

  final String title;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => PulsysSurface(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s2,
      children: [
        Row(
          spacing: PulsysSpacing.s2,
          children: [
            Icon(
              icon,
              color: PulsysColors.textMuted,
              size: PulsysSpacing.iconSize,
            ),
            Expanded(child: CrewSectionTitle(title)),
          ],
        ),
        ...children,
      ],
    ),
  );
}

class _RosterMembers extends StatelessWidget {
  const _RosterMembers({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final child in children) ...[const Divider(height: 1), child],
    ],
  );
}
