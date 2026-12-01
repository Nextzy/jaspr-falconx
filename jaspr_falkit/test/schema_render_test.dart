import 'package:jaspr/jaspr.dart';
import 'package:jaspr_falkit/jaspr_falkit.dart';
import 'package:jaspr_test/server_test.dart';
import 'package:test/test.dart' as vm;

void main() {
  testServer('BlogSchema renders its DateTime fields as ISO strings', (
    tester,
  ) async {
    tester.pumpComponent(
      Document.head(
        children: [
          BlogSchema(name: 'B', dateCreated: DateTime.utc(2026, 1, 2)),
        ],
      ),
    );
    final response = await tester.request('/');

    expect(response.body, contains('"dateCreated":"2026-01-02T00:00:00.000Z"'));
  });

  testServer('SchemaListDataType(schemaList:) renders', (tester) async {
    tester.pumpComponent(
      Document.head(
        children: [
          PersonSchema(
            name: 'Q',
            knows: SchemaListDataType<PersonSchema>(
              schemaList: [PersonSchema(name: 'R')],
            ),
          ),
        ],
      ),
    );
    final response = await tester.request('/');

    expect(response.body, contains('"knows":[{'));
    expect(response.body, contains('"name":"R"'));
  });

  testServer('SchemaGroup accepts a const map member', (tester) async {
    tester.pumpComponent(
      Document.head(
        children: [
          SchemaGroup(
            schemas: const [
              GenericSchema(
                data: {'@context': 'https://schema.org', '@type': 'Thing'},
              ),
            ],
          ),
        ],
      ),
    );
    final response = await tester.request('/');

    expect(response.body, contains('"@graph":[{"@type":"Thing"}]'));
  });

  vm.test('SchemaGroup leaves its member schemaData untouched', () {
    final data = <String, dynamic>{'@context': 'c', '@type': 'T'};
    final member = GenericSchema(data: data);

    SchemaGroup(schemas: [member]);

    vm.expect(member.schemaData['@context'], 'c');
  });

  testServer('SoftwareApplicationSchema renders softwareRequirements', (
    tester,
  ) async {
    tester.pumpComponent(
      Document.head(
        children: [
          SoftwareApplicationSchema(
            name: 'App',
            softwareRequirements: const SchemaDataType(str: 'x'),
          ),
        ],
      ),
    );
    final response = await tester.request('/');

    expect(response.body, contains('"softwareRequirements":"x"'));
  });

  testServer('F9 BlogPostingSchema and BlogSchema write local times in UTC', (
    tester,
  ) async {
    final local = DateTime(2026, 11, 1, 10);
    tester.pumpComponent(
      Document.head(
        children: [
          BlogPostingSchema(
            headline: 'H',
            datePublished: local,
            dateModified: local,
          ),
          BlogSchema(name: 'B', dateCreated: local, dateModified: local),
        ],
      ),
    );
    final body = (await tester.request('/')).body;

    final utc = local.toUtc().toIso8601String();
    expect(utc, endsWith('Z'));
    for (final key in ['datePublished', 'dateModified', 'dateCreated']) {
      expect(body, contains('"$key":"$utc"'), reason: key);
    }
  });

  testServer('F10 BlogSchema writes publisher and author objects', (
    tester,
  ) async {
    tester.pumpComponent(
      Document.head(
        children: [
          BlogSchema(
            name: 'B',
            publisher: 'Acme'.toSchemaDataType(),
            publisherType: 'Organization',
            publisherLogo: 'https://acme.example/logo.png',
            author: 'Ada'.toSchemaDataType(),
            authorType: 'Person',
          ),
        ],
      ),
    );
    final body = (await tester.request('/')).body;

    expect(
      body,
      contains(
        '"publisher":{"@type":"Organization","name":"Acme",'
        '"logo":{"@type":"ImageObject","url":"https://acme.example/logo.png"}}',
      ),
    );
    expect(body, contains('"author":{"@type":"Person","name":"Ada"}'));
  });

  testServer('F10 BlogSchema types a plain-string publisher and author', (
    tester,
  ) async {
    tester.pumpComponent(
      Document.head(
        children: [
          BlogSchema(
            name: 'B',
            publisher: 'Acme'.toSchemaDataType(),
            author: 'Ada'.toSchemaDataType(),
          ),
        ],
      ),
    );
    final body = (await tester.request('/')).body;

    expect(
      body,
      contains('"publisher":{"@type":"Organization","name":"Acme"}'),
    );
    expect(body, contains('"author":{"@type":"Person","name":"Ada"}'));
  });

  testServer('F10 BlogSchema keeps a map publisher as given', (tester) async {
    tester.pumpComponent(
      Document.head(
        children: [
          BlogSchema(
            name: 'B',
            publisher: {
              '@type': 'NewsMediaOrganization',
              'name': 'Acme',
            }.toSchemaDataType(),
            publisherType: 'Organization',
          ),
        ],
      ),
    );
    final body = (await tester.request('/')).body;

    expect(
      body,
      contains('"publisher":{"@type":"NewsMediaOrganization","name":"Acme"}'),
    );
  });

  testServer('F10 BlogSchema reads a value with str and schema as the schema', (
    tester,
  ) async {
    tester.pumpComponent(
      Document.head(
        children: [
          BlogSchema(
            name: 'B',
            author: SchemaDataType<PersonSchema>(
              str: 'Ada',
              schema: PersonSchema.basic(name: 'Grace'),
            ),
          ),
        ],
      ),
    );
    final body = (await tester.request('/')).body;

    expect(body, contains('"name":"Grace"'));
    expect(body, isNot(contains('"name":"Ada"')));
  });

  testServer('F11 scholarlyArticle writes a Map isPartOf', (tester) async {
    tester.pumpComponent(
      Document.head(
        children: [
          ArticleSchema.scholarlyArticle(
            headline: 'H',
            datePublished: '2026-01-01',
            author: 'Ada'.toSchemaDataType(),
            articleBody: 'Body',
            isPartOf: const {
              '@type': 'Periodical',
              'url': 'https://journal.example/vol-1',
            },
          ),
        ],
      ),
    );
    final body = (await tester.request('/')).body;

    expect(
      body,
      contains(
        '"isPartOf":{"@type":"Periodical",'
        '"url":"https://journal.example/vol-1"}',
      ),
    );
  });

  testServer('F12 ContactPointSchema.emergency states no hours or option', (
    tester,
  ) async {
    tester.pumpComponent(
      Document.head(
        children: [ContactPointSchema.emergency(telephone: '+66-2-000-0000')],
      ),
    );
    final body = (await tester.request('/')).body;

    expect(body, contains('"contactType":"emergency"'));
    expect(body, isNot(contains('contactOption')));
    expect(body, isNot(contains('hoursAvailable')));
  });

  testServer('F12 ContactPointSchema.emergency writes the given values', (
    tester,
  ) async {
    tester.pumpComponent(
      Document.head(
        children: [
          ContactPointSchema.emergency(
            telephone: '+66-2-000-0000',
            contactOption: ContactPointSchema.tollFree.toSchemaDataType(),
            hoursAvailable: ContactPointSchema.create24x7Hours()
                .toSchemaDataType(),
          ),
        ],
      ),
    );
    final body = (await tester.request('/')).body;

    expect(body, contains('"contactOption":"TollFree"'));
    expect(body, contains('"hoursAvailable":{'));
    expect(body, isNot(contains('"24/7"')));
  });
}
