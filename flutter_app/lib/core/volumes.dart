import 'dart:io';

/// Archives en plusieurs volumes : .part1.rar / .part2.rar, .rar + .r00 .r01, .001 .002.
class Volumes {
  static final RegExp _partAny = RegExp(r'^(.*)\.part0*(\d+)\.rar$', caseSensitive: false);
  static final RegExp _partTail = RegExp(r'\.part0*\d+\.rar$', caseSensitive: false);
  static final RegExp _rVolume = RegExp(r'\.r\d{2}$', caseSensitive: false);
  static final RegExp _numVolume = RegExp(r'\.\d{3}$');
  static final RegExp _partOne = RegExp(r'\.part(0*)1\.rar$', caseSensitive: false);

  static String _parent(String path) {
    final i = path.lastIndexOf(Platform.pathSeparator);
    return i <= 0 ? (i == 0 ? Platform.pathSeparator : '.') : path.substring(0, i);
  }

  static String _name(String path) {
    final i = path.lastIndexOf(Platform.pathSeparator);
    return i < 0 ? path : path.substring(i + 1);
  }

  static String _join(String dir, String name) => dir.endsWith(Platform.pathSeparator) ? '$dir$name' : '$dir${Platform.pathSeparator}$name';

  /// Premier volume de l'archive à laquelle appartient [path] (ou [path] lui-même).
  static String first(String path) {
    final name = _name(path);
    final dir = _parent(path);
    final m = _partAny.firstMatch(name);
    if (m != null) {
      final tail = _partTail.firstMatch(name);
      if (tail != null) {
        final stem = name.substring(0, tail.start);
        final digits = tail.group(0)!.replaceAll(RegExp(r'\D'), '');
        final width = digits.length;
        final one = '0' * (width - 1).clamp(0, 10) + '1';
        final cand = _join(dir, '$stem.part$one.rar');
        if (File(cand).existsSync()) return cand;
      }
    }
    final r = _rVolume.firstMatch(name);
    if (r != null) {
      final cand = _join(dir, '${name.substring(0, r.start)}.rar');
      if (File(cand).existsSync()) return cand;
    }
    final n = _numVolume.firstMatch(name);
    if (n != null && n.group(0) != '.001') {
      final cand = _join(dir, '${name.substring(0, n.start)}.001');
      if (File(cand).existsSync()) return cand;
    }
    return path;
  }

  /// Tous les volumes, dans l'ordre (le premier en tête).
  static List<String> all(String firstPath) {
    final name = _name(firstPath);
    final dir = _parent(firstPath);
    final out = <String>[firstPath];
    void add(String Function(int) cands, int from) {
      var i = from;
      while (File(_join(dir, cands(i))).existsSync()) {
        out.add(_join(dir, cands(i)));
        i += 1;
      }
    }

    final p = _partOne.firstMatch(name);
    if (p != null) {
      final stem = name.substring(0, p.start);
      final zeros = p.group(1)!.length;
      final width = zeros + 1;
      add((i) => '$stem.part${i.toString().padLeft(width, '0')}.rar', 2);
    } else if (name.toLowerCase().endsWith('.rar')) {
      final stem = name.substring(0, name.length - 4);
      add((i) => '$stem.r${i.toString().padLeft(2, '0')}', 0);
    } else if (name.endsWith('.001')) {
      final stem = name.substring(0, name.length - 4);
      add((i) => '$stem.${i.toString().padLeft(3, '0')}', 2);
    }
    return out;
  }
}
