import 'package:material_ui/material_ui.dart';

import '../../design/surface.dart';
import '../../design/theme.dart';
import '../../design/tokens/colors.dart';
import '../../design/tokens/spacing.dart';
import '../../design/tokens/typography.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../platform/pulsys_api.dart';
import '../records/record_format.dart';

class ProfileIdentityCard extends StatelessWidget {
  const ProfileIdentityCard({super.key, required this.profile});

  final LocalProfile profile;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final identity = profile.identity;
    final name = identity?.displayName;
    final id = identity?.astronautId;
    final missionDetails = _missionDetails(l10n);
    return PulsysSurface(
      radius: PulsysRadii.panel,
      elevated: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: PulsysSpacing.s2,
        children: [
          _identity(l10n, name: name, id: id),
          if (profile.isDemo || identity != null)
            PulsysStatus(
              tone: PulsysTone.neutral,
              icon: profile.isDemo
                  ? Icons.science_outlined
                  : Icons.phone_android,
              label: l10n.profileRow(
                l10n.profileOrigin,
                profile.isDemo ? l10n.pulseDemoTag : l10n.profileOriginLocal,
              ),
            ),
          if (profile.isDemo)
            Text(l10n.profileDemoNotice, style: PulsysTypography.caption),
          ...missionDetails,
          const Divider(height: PulsysSpacing.s2),
          _versions(l10n),
        ],
      ),
    );
  }

  Widget _identity(AppLocalizations l10n, {String? name, String? id}) => Row(
    spacing: PulsysSpacing.s3,
    children: [
      const DecoratedBox(
        decoration: BoxDecoration(
          color: PulsysColors.surfaceRaised,
          shape: BoxShape.circle,
          border: Border.fromBorderSide(
            BorderSide(color: PulsysColors.divider),
          ),
        ),
        child: SizedBox.square(
          dimension: PulsysSpacing.minTarget,
          child: Icon(Icons.person_outline, color: PulsysColors.text),
        ),
      ),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (profile.identity == null) Text(l10n.profileNoIdentity),
            if (name != null)
              Semantics(
                header: true,
                child: Text(name, style: PulsysTypography.sectionTitle),
              ),
            if (id != null)
              Text(
                l10n.profileRow(l10n.profileAstronautId, id),
                style: PulsysTypography.caption,
              ),
          ],
        ),
      ),
    ],
  );

  List<Widget> _missionDetails(AppLocalizations l10n) {
    final identity = profile.identity;
    return [
      if (identity?.missionName case final String mission)
        Text(l10n.profileRow(l10n.profileMission, mission)),
      if (identity?.missionId case final String id)
        Text(l10n.profileRow(l10n.profileMissionId, id)),
      if (identity?.missionEpochUtc case final DateTime epoch)
        Text(l10n.profileRow(l10n.profileMissionEpoch, utcLabel(epoch))),
      if (identity?.profileVersion case final int version)
        Text(l10n.profileRow(l10n.profileIdentityVersion, '$version')),
    ];
  }

  Widget _versions(AppLocalizations l10n) => Wrap(
    spacing: PulsysSpacing.s4,
    runSpacing: PulsysSpacing.s1,
    children: [
      Text(
        l10n.profileRow(l10n.profileCoreVersion, profile.coreVersion),
        style: PulsysTypography.caption,
      ),
      Text(
        l10n.profileRow(l10n.profileRulesVersion, profile.rulesVersion),
        style: PulsysTypography.caption,
      ),
    ],
  );
}
