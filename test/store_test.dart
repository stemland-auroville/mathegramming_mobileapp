import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:snapapp/platform/files_io.dart';
import 'package:snapapp/projects_view.dart';
import 'package:snapapp/store.dart';

void main() {
  late Directory folder;

  setUp(() => folder = Directory.systemTemp.createTempSync('snap_store'));
  tearDown(() => folder.deleteSync(recursive: true));

  test('projects survive a restart and can be overwritten and deleted', () async {
    var store = await Store.openWith(FolderFiles(folder));
    final id = await store.saveProject(
      name: 'Spiral',
      xml: '<project a="é"/>',
      thumbnail: Uint8List.fromList([1, 2]),
    );
    await store.setLastProject(id);
    await store.setPanelWidth(0.5);

    store = await Store.openWith(FolderFiles(folder));
    expect(store.lastProjectId, id);
    expect(store.panelWidth, 0.5);
    expect(store.projects.single.name, 'Spiral');
    expect(await store.readProject(id), '<project a="é"/>');
    expect(store.freeName('spiral'), 'spiral 2');

    await store.saveProject(id: id, name: 'Spiral', xml: '<project/>');
    expect(store.projects, hasLength(1));
    expect(await store.readProject(id), '<project/>');

    await store.deleteProject(id);
    expect(store.projects, isEmpty);
    expect(Directory('${folder.path}/projects').listSync(), isEmpty);
  });

  test('importing a library again replaces it', () async {
    final store = await Store.openWith(FolderFiles(folder));
    await store.saveLibrary('My / Library', 'one', ['Shapes']);
    await store.saveLibrary('My / Library', 'two', ['Shapes']);
    expect(store.libraryWith('Shapes'), 'My / Library');
    expect(store.libraryWith('Motion'), isNull);
    expect(store.libraries, ['My / Library']);
    expect(await store.readLibrary('My / Library'), 'two');
    await store.removeLibrary('My / Library');
    expect(store.libraries, isEmpty);
  });

  test('a draft can be read back and cleared', () async {
    final store = await Store.openWith(FolderFiles(folder));
    expect(await store.readDraft(), isNull);
    await store.saveDraft(const Draft(projectId: null, name: 'A', xml: '<project/>'));
    expect((await store.readDraft())!.xml, '<project/>');
    await store.clearDraft();
    expect(await store.readDraft(), isNull);
  });

  test('two tabs do not undo what the other one saved', () async {
    final one = await Store.openWith(FolderFiles(folder));
    final two = await Store.openWith(FolderFiles(folder));
    await two.saveProject(name: 'From two', xml: '<project/>');
    await one.saveProject(name: 'From one', xml: '<project/>');
    await Future.wait([one.setPanelWidth(0.4), one.setLastProject('x')]);
    final later = await Store.openWith(FolderFiles(folder));
    expect({for (final project in later.projects) project.name}, {'From one', 'From two'});
    expect((later.panelWidth, later.lastProjectId), (0.4, 'x'));
  });

  test('a library is stored once and put back into each project', () async {
    var store = await Store.openWith(FolderFiles(folder));
    await store.saveShared('a1-b2', r'<block $1 é/>');
    await store.saveShared('old', '<old/>');
    const xml = '<project><blocks><!--shared:a1-b2--><mine/></blocks></project>';
    const complete = r'<project><blocks><block $1 é/><mine/></blocks></project>';
    final one = await store.saveProject(name: 'One', xml: xml);
    final two = await store.saveProject(name: 'Two', xml: xml);

    store = await Store.openWith(FolderFiles(folder)); // also clears what nothing uses
    expect(await store.hasShared('old'), isFalse);
    expect(await store.readProject(one), complete);
    await store.deleteProject(one);
    expect(await store.readProject(two), complete);

    // a draft alone also keeps its library
    await store.saveDraft(const Draft(projectId: null, name: 'A', xml: xml));
    await store.deleteProject(two);
    await store.saveShared('other', '<other/>');
    store = await Store.openWith(FolderFiles(folder));
    expect(await store.hasShared('other'), isFalse);
    expect((await store.readDraft())!.xml, complete);
  });

  test('the example is only listed, and stays deleted', () async {
    final picture = Uint8List(1);
    var store = await Store.openWith(FolderFiles(folder));
    await store.addExample('Frog', '<project/>', picture);
    expect(store.projects.single.name, 'Frog');
    expect(store.lastProjectId, isNull);

    await store.deleteProject(store.projects.single.id);
    store = await Store.openWith(FolderFiles(folder));
    await store.addExample('Frog', '<project/>', picture);
    expect(store.projects, isEmpty);
  });

  test('the example does not take the place of earlier work', () async {
    final store = await Store.openWith(FolderFiles(folder));
    final mine = await store.saveProject(name: 'Mine', xml: '<project/>');
    await store.setLastProject(mine);
    await store.addExample('Frog', '<project/>', Uint8List(1));
    expect(store.projects, hasLength(2));
    expect(store.lastProjectId, mine);
  });

  test('day labels', () {
    final now = DateTime(2026, 12, 16, 0, 30);
    expect(dayLabel(DateTime(2026, 12, 16), now), 'today');
    expect(dayLabel(DateTime(2026, 12, 15, 23), now), 'yesterday');
    expect(dayLabel(DateTime(2026, 12, 12), now), '12 Dec');
    expect(dayLabel(DateTime(2025, 12, 12), now), '12 Dec 2025');
  });
}
