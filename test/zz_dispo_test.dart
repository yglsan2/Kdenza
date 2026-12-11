import 'package:agenda_libre/engine.dart';
import 'package:agenda_libre/i18n.dart';
import 'package:agenda_libre/store.dart';
import 'package:agenda_libre/sync/dispo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    gLocale = 'fr';
  });

  test('formatSlotLabel + buildAvailabilityText + buildPollText', () async {
    await initializeDateFormatting('fr', null);
    final s = FreeSlot(DateTime(2026, 12, 14), 9 * 60, 10 * 60);
    expect(formatSlotLabel(s), contains('9h00'));
    expect(buildAvailabilityText([s, s]), contains('•'));
    final poll = buildPollText([s, FreeSlot(DateTime(2026, 12, 15), 14 * 60, 15 * 60), FreeSlot(DateTime(2026, 12, 16), 10 * 60, 11 * 60)], 'Réunion équipe ?');
    expect(poll, contains('A)'));
    expect(poll, contains('C)'));
    expect(poll, contains('Réunion équipe ?'));
  });

  test('parsePollVotes compte les votes +A/+B…', () {
    final v = parsePollVotes(['+A', 'ok +B', '+a encore', 'non', '+C', '+A']);
    expect(v['A'], 3); // '+a encore' vote aussi A (casse-insensible)
    expect(v['B'], 1);
    expect(v['C'], 1);
    expect(v.containsKey('D'), isFalse);
  });
}
