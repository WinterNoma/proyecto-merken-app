import 'package:material_ui/material_ui.dart';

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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(PulsysSpacing.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: PulsysSpacing.s2,
          children: [
            if (identity == null) Text(l10n.profileNoIdentity),
            if (identity?.displayName case final String name)
              Text(name, style: PulsysTypography.componentHeading),
            if (identity?.astronautId case final String id)
              Text(l10n.profileRow(l10n.profileAstronautId, id)),
            if (identity?.missionName case final String mission)
              Text(l10n.profileRow(l10n.profileMission, mission)),
            if (identity?.missionId case final String id)
              Text(l10n.profileRow(l10n.profileMissionId, id)),
            if (identity?.missionEpochUtc case final DateTime epoch)
              Text(l10n.profileRow(l10n.profileMissionEpoch, utcLabel(epoch))),
            if (identity?.profileVersion case final int version)
              Text(l10n.profileRow(l10n.profileIdentityVersion, '$version')),
            if (profile.isDemo || identity != null)
              Text(
                l10n.profileRow(
                  l10n.profileOrigin,
                  profile.isDemo ? l10n.pulseDemoTag : l10n.profileOriginLocal,
                ),
                style: PulsysTypography.bodyStrong,
              ),
            if (profile.isDemo) Text(l10n.profileDemoNotice),
            Text(l10n.profileRow(l10n.profileCoreVersion, profile.coreVersion)),
            Text(
              l10n.profileRow(l10n.profileRulesVersion, profile.rulesVersion),
            ),
          ],
        ),
      ),
    );
  }
}
