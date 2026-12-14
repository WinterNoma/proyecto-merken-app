import 'package:material_ui/material_ui.dart';

import '../../../design/surface.dart';
import '../../../design/theme.dart';
import '../../../design/tokens/spacing.dart';
import '../../../l10n/generated/app_localizations.dart';

class RecordHistoryFeedback extends StatelessWidget {
  const RecordHistoryFeedback(
    this.message, {
    super.key,
    this.onRetry,
    this.loading = false,
  });

  final String message;
  final VoidCallback? onRetry;
  final bool loading;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: PulsysSpacing.s2,
    children: <Widget>[
      Semantics(
        liveRegion: true,
        child: PulsysStatus(
          tone: PulsysTone.neutral,
          label: message,
          icon: onRetry == null ? Icons.history : Icons.error_outline,
        ),
      ),
      if (loading) const ExcludeSemantics(child: LinearProgressIndicator()),
      if (onRetry != null)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton(
            onPressed: onRetry,
            child: Text(AppLocalizations.of(context).pulseHistoryRetry),
          ),
        ),
    ],
  );
}
