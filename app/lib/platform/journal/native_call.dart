import 'package:flutter_rust_bridge/flutter_rust_bridge.dart' show FrbException;

import '../generated/api.dart' as ffi;
import '../pulsys_api.dart';

Future<T> callRust<T>(Future<T> Function() operation) async {
  try {
    return await operation();
  } on ffi.ApiError catch (error) {
    throw ApiError(
      code: error.code,
      field: error.field,
      message: error.message,
    );
  } on FrbException {
    throw const ApiError(
      code: ApiErrorCodes.storageError,
      message: 'The native store operation failed.',
    );
  }
}
