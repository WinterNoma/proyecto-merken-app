import 'package:material_ui/material_ui.dart';

import '../../../design/tokens/spacing.dart';
import '../../../design/tokens/typography.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../platform/pulsys_api.dart';
import '../../records/record_format.dart';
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s2,
      children: [
        CrewSectionTitle(l10n.crewFeedSource),
        OutlinedButton(
          onPressed: controller.canRefresh ? controller.refreshFeed : null,
          child: Text(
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
    Text(l10n.crewFeedReceived(utcLabel(snapshot.receivedAtUtc))),
    Text(l10n.crewFeedCounts(snapshot.stored, snapshot.skipped)),
    if (snapshot.members.isEmpty) Text(l10n.crewNoFeedMembers),
    for (final member in snapshot.members)
      _CrewOption(
        name: member.name,
        id: l10n.crewFeedMemberId(member.key.memberId),
        selected: _isSelected(member.key),
        onSelect: controller.phase == null
            ? () => controller.select(FeedImport(member.key))
            : null,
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: PulsysSpacing.s2,
      children: [
        CrewSectionTitle(l10n.crewArchiveSource),
        if (controller.readingArchive) CrewNotice(l10n.crewArchiveLoading),
        if (controller.archiveFailed) ...[
          CrewNotice(l10n.crewArchiveFailed),
          OutlinedButton(
            onPressed: controller.phase == null ? controller.readArchive : null,
            child: Text(l10n.crewRetry),
          ),
        ],
        if (_archiveEmpty) Text(l10n.crewArchiveEmpty),
        for (final member in controller.archive)
          _CrewOption(
            name: member.name,
            id: l10n.crewArchiveMemberId(member.astronautId),
            selected: member.astronautId == selectedId,
            onSelect: controller.phase == null
                ? () => controller.select(ArchiveImport(member.astronautId))
                : null,
          ),
      ],
    );
  }

  bool get _archiveEmpty =>
      !controller.readingArchive &&
      !controller.archiveFailed &&
      controller.archive.isEmpty;
}

class _CrewOption extends StatelessWidget {
  const _CrewOption({
    required this.name,
    required this.id,
    required this.selected,
    required this.onSelect,
  });

  final String name;
  final String id;
  final bool selected;
  final VoidCallback? onSelect;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    child: OutlinedButton(
      style: OutlinedButton.styleFrom(
        alignment: AlignmentDirectional.centerStart,
        minimumSize: const Size(0, PulsysSpacing.minTarget),
        padding: const EdgeInsets.all(PulsysSpacing.s3),
      ),
      onPressed: onSelect,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(name, style: selected ? PulsysTypography.bodyStrong : null),
          Text(id, style: PulsysTypography.caption),
        ],
      ),
    ),
  );
}
