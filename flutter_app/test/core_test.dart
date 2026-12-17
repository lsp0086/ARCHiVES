import 'dart:io';

import 'package:archives_desktop/core/i18n.dart';
import 'package:archives_desktop/core/name_simplifier.dart';
import 'package:archives_desktop/core/strings.dart';
import 'package:archives_desktop/core/strings_extra.dart';
import 'package:archives_desktop/core/volumes.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('NameSimplifier', () {
    test('baseName', () {
      expect(NameSimplifier.baseName('a.tar.gz'), 'a');
      expect(NameSimplifier.baseName('Film.part01.rar'), 'Film');
      expect(NameSimplifier.baseName('x.zip.001'), 'x');
      expect(NameSimplifier.baseName('A_B.7z'), 'A_B');
      expect(NameSimplifier.baseName('archive'), 'archive');
    });

    test('simplify', () {
      expect(NameSimplifier.simplify('SkyUI-3-12604-5-2-1-1700000000'), 'SkyUI');
      expect(NameSimplifier.simplify('My_Great.Mod_v1.2.3 [Official] (x64)'), 'My Great Mod v1.2.3');
      expect(
        NameSimplifier.simplify('Un nom vraiment beaucoup trop long pour un dossier d\'extraction', maxLength: 30),
        'Un nom vraiment beaucoup trop',
      );
    });

    test('folderName', () {
      expect(NameSimplifier.folderName('A_B.7z', simplifyName: false, maxLength: 40), 'A_B');
      expect(NameSimplifier.folderName('A_B.7z', simplifyName: true, maxLength: 40), 'A B');
    });

    test('unique', () {
      final dir = Directory.systemTemp.createTempSync('arch-names');
      addTearDown(() => dir.deleteSync(recursive: true));
      final first = NameSimplifier.unique('Archive', dir.path, ext: 'zip');
      expect(first, '${dir.path}/Archive.zip');
      File(first).writeAsStringSync('x');
      expect(NameSimplifier.unique('Archive', dir.path, ext: 'zip'), '${dir.path}/Archive 2.zip');
    });
  });

  group('Volumes', () {
    late Directory dir;

    setUp(() => dir = Directory.systemTemp.createTempSync('arch-vol'));
    tearDown(() => dir.deleteSync(recursive: true));

    void touch(String name) => File('${dir.path}/$name').writeAsStringSync('x');

    test('part rar', () {
      touch('Film.part01.rar');
      touch('Film.part02.rar');
      touch('Film.part03.rar');
      expect(Volumes.first('${dir.path}/Film.part02.rar'), '${dir.path}/Film.part01.rar');
      expect(Volumes.all('${dir.path}/Film.part01.rar'), [
        '${dir.path}/Film.part01.rar',
        '${dir.path}/Film.part02.rar',
        '${dir.path}/Film.part03.rar',
      ]);
    });

    test('rar + r00', () {
      touch('a.rar');
      touch('a.r00');
      touch('a.r01');
      expect(Volumes.first('${dir.path}/a.r01'), '${dir.path}/a.rar');
      expect(Volumes.all('${dir.path}/a.rar').length, 3);
    });

    test('001', () {
      touch('x.zip.001');
      touch('x.zip.002');
      expect(Volumes.first('${dir.path}/x.zip.002'), '${dir.path}/x.zip.001');
      expect(Volumes.all('${dir.path}/x.zip.001').length, 2);
    });

    test('fichier seul', () {
      touch('b.zip');
      expect(Volumes.first('${dir.path}/b.zip'), '${dir.path}/b.zip');
      expect(Volumes.all('${dir.path}/b.zip'), ['${dir.path}/b.zip']);
    });
  });

  group('I18n', () {
    test('toutes les langues sont présentes', () {
      for (final e in translations.entries) {
        expect(e.value.length, 7, reason: e.key);
        expect(e.value.contains(''), isFalse, reason: e.key);
      }
      for (final e in extraTranslations.entries) {
        expect(e.value.length, 7, reason: e.key);
      }
    });

    test('correspondance des langues', () {
      expect(I18n.match('zh-Hans-CN'), 'zh-Hans');
      expect(I18n.match('zh_CN'), 'zh-Hans');
      expect(I18n.match('zh-Hant-TW'), 'zh-Hant');
      expect(I18n.match('zh_HK'), 'zh-Hant');
      expect(I18n.match('fr-CA'), 'fr');
      expect(I18n.match('ja-JP'), 'ja');
      expect(I18n.match('ko-KR'), 'ko');
      expect(I18n.match('de-DE'), isNull);
      expect(I18n.systemLang(['de-DE', 'zh-TW']), 'zh-Hant');
      expect(I18n.systemLang(['de-DE']), 'en');
      expect(I18n.resolve('ja'), 'ja');
      expect(I18n.resolve('de'), I18n.systemLang());
    });

    test('traductions', () {
      I18n.instance.setup('zh-Hans');
      expect(L('Réglages'), '设置');
      expect(L('Longueur maximale du nom : {n} caractères', {'n': 40}), '名称最大长度：40 个字符');
      I18n.instance.set('ja');
      expect(L('Extraction'), '展開');
      I18n.instance.set('ko');
      expect(L('Extraction'), '압축 풀기');
      I18n.instance.set('zh-Hant');
      expect(L('Extraction'), '解壓縮');
      I18n.instance.set('fr');
      expect(L('Extraction'), 'Extraction');
      I18n.instance.set('auto');
    });
  });
}
