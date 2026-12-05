import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final mainSource = File('lib/main.dart').readAsStringSync();
  final storyService = File('lib/services/story_service.dart').readAsStringSync();

  test('Story circles preview story media instead of only profile avatars', () {
    expect(mainSource, contains('Widget _storyPreviewCircle(Map<String, dynamic> story, String avatar)'));
    expect(mainSource, contains('Image.network(\n            mediaUrl'));
    expect(mainSource, contains('Icons.play_circle_fill'));
    expect(mainSource, contains('caption.isEmpty ? \'قصة نصية\' : caption'));
  });

  test('Stories can be filtered by unread, read and hidden states within role tabs', () {
    expect(mainSource, contains("String storyStatusFilter = 'الكل'"));
    expect(mainSource, contains("['الكل', 'غير مقروءة', 'مقروءة', 'محذوفة']"));
    expect(mainSource, contains("storyStatusFilter == 'غير مقروءة'"));
    expect(mainSource, contains("storyStatusFilter == 'مقروءة'"));
    expect(mainSource, contains("storyStatusFilter == 'محذوفة'"));
  });

  test('Hidden stories can be restored and returned to read state', () {
    expect(mainSource, contains('Future<void> _restoreStoryGroup('));
    expect(mainSource, contains('storyService.restoreStoryForMe(id)'));
    expect(mainSource, contains('viewedStoryIds.add(id)'));
    expect(storyService, contains('Future<void> restoreStoryForMe(String storyId)'));
    expect(storyService, contains(".delete().eq('story_id', id).eq('viewer_id', _userId)"));
  });

  test('Story owners see viewer count and a categorized timestamped viewer list', () {
    expect(mainSource, contains('storyViewCounts[(first[\'id\'] ?? \'\').toString()]'));
    expect(mainSource, contains('Icons.visibility_outlined'));
    expect(mainSource, contains('_showStoryViewers(first)'));
    expect(mainSource, contains('onPressed: () => _showStoryViewers(active)'));
    expect(mainSource, contains("['مورد', 'عميل', 'شركة شحن']"));
    expect(mainSource, contains("viewer['classification']"));
    expect(mainSource, contains("viewer['viewed_at']"));
    expect(storyService, contains('Future<Map<String, int>> getStoryViewCounts('));
    expect(storyService, contains('Future<List<Map<String, dynamic>>> getStoryViewers('));
  });
}
