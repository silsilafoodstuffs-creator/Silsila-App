import 'package:flutter/foundation.dart';

/// Fixed ERP layout defaults. User-configurable Studio profiles have been removed.
class ErpScreenLayoutProfiles {
  ErpScreenLayoutProfiles._();

  static final ValueNotifier<Map<String, dynamic>> profiles =
      ValueNotifier<Map<String, dynamic>>(<String, dynamic>{});

  @visibleForTesting
  static void resetForTesting() => profiles.value = <String, dynamic>{};

  static Map<String, dynamic> forScreen(String screen) => const <String, dynamic>{};
}
