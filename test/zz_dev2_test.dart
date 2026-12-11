import 'package:agenda_libre/integrations/dev_api2.dart';
import 'package:agenda_libre/integrations/dev_api.dart';
import 'package:agenda_libre/integrations/dev_sync.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parseTodoistTasks', () {
    final t = parseTodoistTasks('[{"id":123,"content":"Corriger le bug login"},{"id":124,"content":"Revue PR"}]');
    expect(t.length, 2);
    expect(t[0].id, 'td-123');
    expect(t[0].service, 'todoist');
    expect(t[0].title, 'Corriger le bug login');
    expect(t[0].emoji, '✅');
  });

  test('parseAsanaTasks ignore les tâches terminées', () {
    final t = parseAsanaTasks('{"data":[{"gid":"1","name":"Tâche A","permalink_url":"https://app.asana.com/0/1","completed":false},{"gid":"2","name":"Finie","completed":true}]}');
    expect(t.length, 1);
    expect(t[0].id, 'as-1');
    expect(t[0].service, 'asana');
  });

  test('parseJiraSearch', () {
    final t = parseJiraSearch('{"issues":[{"key":"PROJ-42","fields":{"summary":"Déployer","status":{"name":"In Progress"}}}]}', host: 'acme.atlassian.net');
    expect(t.length, 1);
    expect(t[0].id, 'jr-PROJ-42');
    expect(t[0].title, 'PROJ-42 : Déployer');
    expect(t[0].url, 'https://acme.atlassian.net/browse/PROJ-42');
  });

  test('parseNotionQuery + notionPageTitle', () {
    final t = parseNotionQuery('{"results":[{"id":"abc","url":"https://notion.so/abc","properties":{"Name":{"type":"title","title":[{"plain_text":"Écrire la doc"}]}}}]}');
    expect(t.length, 1);
    expect(t[0].id, 'no-abc');
    expect(t[0].title, 'Écrire la doc');
  });

  test('ticketsClosedRemotely couvre tous les préfixes dev', () {
    const open = <DevTicket>[];
    final closed = ticketsClosedRemotely(<String>['gh-1', 'lin-2', 'td-3', 'as-4', 'jr-5', 'no-6', 'autre'], open);
    expect(closed.length, 6);
    expect(closed, isNot(contains('autre')));
  });
}
