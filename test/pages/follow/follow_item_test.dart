import 'dart:io';

import 'package:PiliPlus/models/local_favorite.dart';
import 'package:PiliPlus/models_new/follow/list.dart';
import 'package:PiliPlus/pages/follow/widgets/follow_item.dart';
import 'package:PiliPlus/utils/local_favorites.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late Directory directory;
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp(
      'local_follow_button_test',
    );
    Hive.init(directory.path);
    GStorage.setting = await Hive.openBox<dynamic>('setting');
    GStorage.localCache = await Hive.openBox<dynamic>('localCache');
    await LocalFavorites.init();
  });
  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  testWidgets('follow button updates after local follows change elsewhere', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FollowItem(
            item: FollowItemModel(mid: 42, uname: 'Local UP', attribute: -1),
            isOwner: true,
          ),
        ),
      ),
    );
    expect(find.text('关注'), findsOneWidget);
    final button = find.byType(FilledButton);
    final initialStyle = tester.widget<FilledButton>(button).style!;

    await tester.runAsync(
      () => LocalFavorites.add(
        LocalFavorites.users,
        const LocalFavorite(id: '42', title: 'Local UP'),
      ),
    );
    await tester.pump();
    expect(find.text('已关注'), findsOneWidget);
    expect(find.text('关注'), findsNothing);
    final followedStyle = tester.widget<FilledButton>(button).style!;
    expect(
      followedStyle.foregroundColor?.resolve({}),
      isNot(initialStyle.foregroundColor?.resolve({})),
    );

    await tester.runAsync(
      () => LocalFavorites.remove(LocalFavorites.users, 42),
    );
    await tester.pump();
    expect(find.text('关注'), findsOneWidget);
    expect(find.text('已关注'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
