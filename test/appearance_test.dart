import 'dart:convert';

import 'package:ebooks/features/settings/appearance.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('appearance mode survives a reload', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final AppearanceStore store = await AppearanceStore.open();
    expect(store.value.mode, AppearanceMode.system);

    await store.update(const AppearanceSettings(mode: AppearanceMode.dark));
    expect(store.value.mode, AppearanceMode.dark);

    SharedPreferences.setMockInitialValues(<String, Object>{
      'appearance_v1': jsonEncode(
        const AppearanceSettings(mode: AppearanceMode.light).toJson(),
      ),
    });
    final AppearanceStore reloaded = await AppearanceStore.open();
    expect(reloaded.value.mode, AppearanceMode.light);
  });

  test('unknown mode falls back to system', () {
    expect(
      AppearanceSettings.fromJson(<String, dynamic>{'mode': 'neon'}).mode,
      AppearanceMode.system,
    );
  });
}
