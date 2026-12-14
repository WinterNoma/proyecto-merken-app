import 'package:material_ui/material_ui.dart';

import '../../../design/tokens/spacing.dart';
import '../../../l10n/generated/app_localizations.dart';

class RecordHistoryFeedback extends StatelessWidget {
  const RecordHistoryFeedback(this.message, {super.key, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: PulsysSpacing.s2,
    children: <Widget>[
      Semantics(liveRegion: true, child: Text(message)),
      if (onRetry != null)
        OutlinedButton(
          onPressed: onRetry,
          child: Text(AppLocalizations.of(context).pulseHistoryRetry),
        ),
    ],
  );
}
