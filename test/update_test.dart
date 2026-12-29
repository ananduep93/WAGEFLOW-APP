import 'package:flutter_test/flutter_test.dart';
import 'package:wageflow/core/services/app_updates.dart';

void main() {
  final valid = {
    'tag_name': 'v1.10.0',
    'prerelease': false,
    'draft': false,
    'assets': [
      {
        'name': 'Kooli-1.10.0.apk',
        'state': 'uploaded',
        'digest': 'sha256:${"a" * 64}',
        'size': 1234
      }
    ]
  };
  test('Update uses numeric version ordering, exact APK and digest', () {
    final release = Release.newer(valid, '1.9.9')!;
    expect(release.version, '1.10.0');
    expect(release.digest, 'a' * 64);
    expect(release.size, 1234);
  });
  test('Updates still select the universal APK alongside a phone download', () {
    final release = Release.newer({
      ...valid,
      'assets': [
        {
          'name': 'Kooli-1.10.0-arm64.apk',
          'state': 'uploaded',
          'digest': 'sha256:${"b" * 64}',
          'size': 567
        },
        ...valid['assets'] as List,
      ]
    }, '1.2.0')!;
    expect(release.size, 1234);
    expect(release.digest, 'a' * 64);
  });
  test('Skip equal, older, draft and preview releases', () {
    for (final installed in ['1.10.0', '1.10.1', '2.0.0']) {
      expect(Release.newer(valid, installed), isNull);
    }
    for (final field in ['draft', 'prerelease']) {
      expect(Release.newer({...valid, field: true}, '1.0.0'), isNull);
    }
    expect(
        Release.newer({...valid, 'tag_name': 'v2.0.0-beta'}, '1.0.0'), isNull);
  });
  test('Do not install missing or unverified APKs', () {
    expect(() => Release.newer({...valid, 'assets': []}, '1.0.0'),
        throwsStateError);
    expect(
        () => Release.newer({
              ...valid,
              'assets': [
                {
                  'name': 'Kooli-1.10.0.apk',
                  'state': 'uploaded',
                  'digest': 'bad',
                  'size': 1234
                }
              ]
            }, '1.0.0'),
        throwsFormatException);
  });
}
