import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:magicai_mobile/screens/native_social_screen.dart';
import 'package:magicai_mobile/screens/social/social_post_report_screen.dart';
import 'package:magicai_mobile/services/mobile_api.dart';
import 'package:magicai_mobile/services/social_post_service.dart';
import 'package:magicai_mobile/theme/app_theme.dart';

import 'mobile_api_test.dart' show MemorySecureStore, license, jsonResponse;

MobileApi _mockSocialApi(
  Future<dynamic> Function(String method, String path, Map body) handler,
) {
  final store = MemorySecureStore()
    ..values.addAll({
      'access_token': 'private-token',
      'instance_hash': 'a' * 64,
    });
  return MobileApi(
    store: store,
    client: MockClient((request) async {
      if (request.url.path.endsWith('/license')) return jsonResponse(license());
      final path =
          request.url.path.replaceFirst('/api/mobile/v1', '') +
          (request.url.hasQuery ? '?${request.url.query}' : '');
      final body = request.body.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(request.body) as Map;
      return jsonResponse(await handler(request.method, path, body));
    }),
  );
}

const _accounts = <Map<String, dynamic>>[
  {
    'id': '7',
    'platform': 'x',
    'displayName': 'X',
    'handle': '@team',
    'isConnected': true,
  },
  {
    'id': '12',
    'platform': 'youtube',
    'displayName': 'YouTube',
    'handle': 'MagicAI Channel',
    'isConnected': true,
  },
];

Map<String, dynamic> _post({
  String id = '42',
  String status = 'draft',
  String platform = 'x',
  String accountId = '7',
  String? mediaUrl = 'https://magicai.example.test/uploads/clip.mp4',
  String? mediaType = 'video',
  String? scheduledAt,
}) => {
  'id': id,
  'title': '',
  'caption': 'Launch campaign video caption',
  'platforms': [platform],
  'accountId': accountId,
  'accountName': '@team',
  'mediaUrl': mediaUrl,
  'mediaType': mediaType,
  'status': status,
  'tone': 'Engaging',
  'createdAt': '2026-12-20T10:00:00Z',
  'scheduledAt': scheduledAt,
  'publishedAt': status == 'published' ? '2026-12-21T12:00:00Z' : null,
  'analytics': {'metrics': []},
};

Widget _app(Widget child) => MaterialApp(
  theme: AppTheme.darkTheme,
  home: Scaffold(body: child),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('post cards show status-appropriate Edit, Schedule, and Copy actions', (
    tester,
  ) async {
    final posts = [
      _post(id: '1', status: 'draft'),
      _post(id: '2', status: 'scheduled', scheduledAt: '2026-12-30T10:00:00Z'),
      _post(id: '3', status: 'published'),
      _post(id: '4', status: 'failed'),
    ];
    final api = _mockSocialApi((method, path, body) async {
      if (path == '/social-media/platforms') return _accounts;
      return {'data': posts, 'current_page': 1, 'last_page': 1};
    });

    await tester.pumpWidget(_app(ServerSocialScreen(api: api)));
    await tester.pumpAndSettle();

    final draftCard = find.byKey(const ValueKey('social-post-1'));
    expect(find.descendant(of: draftCard, matching: find.text('Edit')), findsOneWidget);
    expect(find.descendant(of: draftCard, matching: find.text('Schedule')), findsOneWidget);
    expect(find.descendant(of: draftCard, matching: find.text('Copy')), findsOneWidget);

    final scheduledCard = find.byKey(const ValueKey('social-post-2'));
    expect(find.descendant(of: scheduledCard, matching: find.text('Edit')), findsOneWidget);
    expect(find.descendant(of: scheduledCard, matching: find.text('Schedule')), findsNothing);
    expect(find.descendant(of: scheduledCard, matching: find.text('Copy')), findsOneWidget);

    final publishedCard = find.byKey(const ValueKey('social-post-3'));
    await tester.scrollUntilVisible(publishedCard, 300);
    await tester.pumpAndSettle();
    expect(find.descendant(of: publishedCard, matching: find.text('Edit')), findsNothing);
    expect(find.descendant(of: publishedCard, matching: find.text('Schedule')), findsNothing);
    expect(find.descendant(of: publishedCard, matching: find.text('Copy')), findsOneWidget);

    final failedCard = find.byKey(const ValueKey('social-post-4'));
    await tester.scrollUntilVisible(failedCard, 300);
    await tester.pumpAndSettle();
    expect(find.descendant(of: failedCard, matching: find.text('Edit')), findsOneWidget);
    expect(find.descendant(of: failedCard, matching: find.text('Schedule')), findsOneWidget);
    expect(find.descendant(of: failedCard, matching: find.text('Copy')), findsOneWidget);
  });

  testWidgets('editing a draft retains media preview and sends PUT update without re-upload', (
    tester,
  ) async {
    String? sentMethod;
    String? sentPath;
    Map? sentBody;
    final draft = _post(id: '15', status: 'draft');
    final api = _mockSocialApi((method, path, body) async {
      if (path == '/social-media/platforms') return _accounts;
      if (path.startsWith('/social-media/posts?')) {
        return {'data': [draft], 'current_page': 1, 'last_page': 1};
      }
      sentMethod = method;
      sentPath = path;
      sentBody = body;
      return {'status': true, 'data': draft};
    });

    await tester.pumpWidget(_app(ServerSocialScreen(api: api)));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Edit'));
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();

    expect(find.text('Edit post'), findsOneWidget);
    expect(find.text('Attached video'), findsOneWidget);
    expect(find.text('Video attached'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Post body'),
      'Updated draft caption',
    );
    await tester.tap(find.text('Save draft'));
    await tester.pumpAndSettle();

    expect(sentMethod, 'PUT');
    expect(sentPath, '/social-media/posts/15');
    expect(sentBody!['caption'], 'Updated draft caption');
    expect(sentBody!['status'], 'draft');
    expect(sentBody!.containsKey('media_url'), isFalse);
    expect(sentBody!.containsKey('remove_media'), isFalse);
  });

  testWidgets('copying a published post opens pre-filled composer and creates new POST', (
    tester,
  ) async {
    String? sentMethod;
    String? sentPath;
    Map? sentBody;
    final published = _post(
      id: '99',
      status: 'published',
      mediaUrl: 'https://magicai.example.test/uploads/hero.png',
      mediaType: 'image',
    );
    final api = _mockSocialApi((method, path, body) async {
      if (path == '/social-media/platforms') return _accounts;
      if (path.startsWith('/social-media/posts?')) {
        return {'data': [published], 'current_page': 1, 'last_page': 1};
      }
      sentMethod = method;
      sentPath = path;
      sentBody = body;
      return {'status': true, 'data': published};
    });

    await tester.pumpWidget(_app(ServerSocialScreen(api: api)));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Copy'));
    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();

    expect(find.text('Copy post'), findsOneWidget);
    expect(find.text('Attached image'), findsOneWidget);
    await tester.tap(find.text('Save draft'));
    await tester.pumpAndSettle();

    expect(sentMethod, 'POST');
    expect(sentPath, '/social-media/posts');
    expect(sentBody!['caption'], 'Launch campaign video caption');
    expect(sentBody!['media_url'], 'https://magicai.example.test/uploads/hero.png');
    expect(sentBody!['media_type'], 'image');
    expect(sentBody!['status'], 'draft');
  });

  testWidgets('YouTube post requires video and auto-fills title from caption if blank', (
    tester,
  ) async {
    Map? saved;
    final api = _mockSocialApi((method, path, body) async {
      saved = body;
      return {'status': true};
    });

    await tester.pumpWidget(
      _app(
        SocialPostComposer(
          api: api,
          accounts: _accounts,
          initialPost: _post(
            id: '55',
            status: 'draft',
            platform: 'youtube',
            accountId: '12',
            mediaUrl: null,
            mediaType: null,
          ),
          initialSchedule: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Schedule post'));
    await tester.tap(find.text('Schedule post'));
    await tester.pumpAndSettle();
    expect(
      find.text('Attach a video before scheduling or publishing to YouTube.'),
      findsOneWidget,
    );
    expect(saved, isNull);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Media URL (optional)'),
      'https://magicai.example.test/uploads/demo.mp4',
    );
    await tester.ensureVisible(find.byType(DropdownButtonFormField<String>));
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Video').last);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Schedule post'));
    await tester.tap(find.text('Schedule post'));
    await tester.pumpAndSettle();

    expect(saved, isNotNull);
    expect(saved!['title'], 'Launch campaign video caption');
    expect(saved!['media_type'], 'video');
  });

  testWidgets('Post report screen renders Edit & Schedule for draft and Copy for published', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final draft = _post(id: '10', status: 'draft');
    final api = _mockSocialApi((method, path, body) async => draft);

    await tester.pumpWidget(
      _app(
        SocialPostReportScreen(
          api: api,
          initialPost: draft,
          accounts: _accounts,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Edit & Schedule'), findsOneWidget);
    expect(find.text('Copy / Reuse Post'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('SocialPostService update and duplicate validate post IDs', () async {
    final service = SocialPostService(_mockSocialApi((_, _, _) async => {}));
    await expectLater(service.update('abc', {}), throwsA(isA<ApiFailure>()));
    await expectLater(service.duplicate('../1'), throwsA(isA<ApiFailure>()));
  });

  test('socialPostMediaInfo resolves relative paths and thumbnail fallbacks', () {
    final videoInfo = socialPostMediaInfo({
      'video': '/uploads/mobile-social/1/demo.mp4',
      'thumbnail_url': '/uploads/mobile-social/thumbnails/demo.jpg',
      'media_type': 'video',
    }, baseUrl: 'https://ai.zoomnearby.com');
    expect(videoInfo.isVideo, isTrue);
    expect(
      videoInfo.videoUrl,
      'https://ai.zoomnearby.com/uploads/mobile-social/1/demo.mp4',
    );
    expect(
      videoInfo.thumbnailUrl,
      'https://ai.zoomnearby.com/uploads/mobile-social/thumbnails/demo.jpg',
    );

    final imageInfo = socialPostMediaInfo({
      'image': '/storage/posts/hero.png',
    }, baseUrl: 'https://ai.zoomnearby.com');
    expect(imageInfo.isVideo, isFalse);
    expect(imageInfo.images, ['https://ai.zoomnearby.com/storage/posts/hero.png']);
    expect(
      imageInfo.thumbnailUrl,
      'https://ai.zoomnearby.com/storage/posts/hero.png',
    );
  });

  testWidgets('video card with thumbnailUrl renders thumbnail image and play overlay', (
    tester,
  ) async {
    final postWithThumb = {
      ..._post(id: '77', status: 'published', mediaType: 'video'),
      'thumbnailUrl': 'https://magicai.example.test/uploads/thumb.jpg',
    };
    await tester.pumpWidget(
      _app(
        SocialPostCard(
          post: postWithThumb,
          onReport: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(Image), findsOneWidget);
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
    expect(tester.widget<Image>(find.byType(Image)).fit, BoxFit.cover);
    expect(tester.takeException(), isNull);
  });
}
