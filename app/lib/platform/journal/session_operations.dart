import 'dart:async';

import '../pulsys_api.dart';
import 'native_call.dart';

final class SessionOperations {
  final _running = <Future<void>>{};
  bool _exclusive = false;
  Future<void>? _closing;

  Future<T> run<T>(Future<T> Function() operation) async {
    if (_closing != null) {
      throw const ApiError(
        code: ApiErrorCodes.closed,
        message: 'The store session is closed.',
      );
    }
    final completion = Completer<void>();
    _running.add(completion.future);
    try {
      return await callRust(operation);
    } finally {
      _running.remove(completion.future);
      completion.complete();
    }
  }

  Future<T> runExclusive<T>(Future<T> Function() operation) => run(() async {
    if (_exclusive) {
      throw const ApiError(
        code: ApiErrorCodes.busy,
        message: 'Another pending action or DEMO change is in progress.',
      );
    }
    _exclusive = true;
    try {
      return await operation();
    } finally {
      _exclusive = false;
    }
  });

  Future<void> close(Future<void> Function() closeSession) {
    if (_closing case final closing?) {
      return closing;
    }
    final completion = Completer<void>();
    _closing = completion.future;
    completion.complete(_finish(closeSession));
    return completion.future;
  }

  Future<void> _finish(Future<void> Function() closeSession) async {
    await Future.wait<void>(_running.toList());
    await callRust(closeSession);
  }
}
