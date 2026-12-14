import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pulsys/platform/device/app_environment.dart';
import 'package:pulsys/platform/rust_adapter.dart';

final class PulseFlowStore {
  const PulseFlowStore._(this._directory, this._appVersion);

  final Directory _directory;
  final String _appVersion;

  static Future<PulseFlowStore> create(String prefix) async {
    final environment = await AppEnvironment.load();
    final directory = await environment.privateDirectory.createTemp(prefix);
    addTearDown(() => directory.delete(recursive: true));
    return PulseFlowStore._(directory, environment.appVersion);
  }

  Future<RustAdapter> open() async {
    final adapter = await RustAdapter.open(
      privateDirectory: _directory,
      appVersion: _appVersion,
    );
    addTearDown(adapter.close);
    return adapter;
  }
}
