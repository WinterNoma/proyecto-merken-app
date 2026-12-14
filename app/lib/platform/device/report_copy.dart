import 'package:flutter/services.dart';

import '../pulsys_api.dart';

const _channel = MethodChannel('com.pulsys.app/reports');
const _copyError = ApiError(
  code: ApiErrorCodes.storageError,
  message: 'The report copy could not be saved.',
);

Future<ExportCopyResult> saveReportCopy(ExportReceipt receipt) async {
  try {
    final result = await _channel.invokeMethod<String>('saveExportCopy', {
      'path': receipt.path,
      'bytes': receipt.bytes,
    });
    return switch (result) {
      'saved' => ExportCopyResult.saved,
      'cancelled' => ExportCopyResult.cancelled,
      _ => throw _copyError,
    };
  } on MissingPluginException {
    throw _copyError;
  } on PlatformException catch (error) {
    if (error.code == ApiErrorCodes.busy) {
      throw const ApiError(
        code: ApiErrorCodes.busy,
        message: 'Finish saving the previous copy first.',
      );
    }
    throw _copyError;
  }
}
