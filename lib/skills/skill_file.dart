import 'dart:convert';
import 'dart:typed_data';

import '../levels/level_progress.dart' show Resource;
import 'skill.dart';

/// Why a skill file can't be used, in words for the user.
class SkillFileProblem implements Exception {
  const SkillFileProblem(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The answers in a skill file, before anything is put into levels.
class SkillAnswers {
  const SkillAnswers({
    required this.name,
    this.topics = const [],
    this.challenges = const [],
    this.levels,
    this.resources = const [],
  });

  final String name;
  final List<String> topics;
  final List<({String text, ChallengeSize? size})> challenges;

  /// How many levels were asked for, if any.
  final int? levels;
  final List<Resource> resources;
}

const mostSkillLevels = 20;
const mostSkillItems = 500;
const mostSkillBytes = 200 * 1024;
const longestSkillName = 60;
const _longestLine = 300;

/// The text of a chosen file. Throws a [SkillFileProblem] if it isn't text.
String readSkillText(Uint8List bytes) {
  if (bytes.length > mostSkillBytes) {
    throw const SkillFileProblem(
      'That file is too big for a skill file. Please choose a text file.',
    );
  }
  bool startsWith(List<int> start) =>
      bytes.length >= start.length &&
      [for (var i = 0; i < start.length; i++) bytes[i] == start[i]]
          .every((same) => same);

  final String text;
  if (startsWith([0xFF, 0xFE]) || startsWith([0xFE, 0xFF])) {
    // "Unicode" in older versions of Notepad.
    final endian = bytes[0] == 0xFF ? Endian.little : Endian.big;
    final data = ByteData.sublistView(bytes);
    text = String.fromCharCodes([
      for (var i = 2; i + 1 < bytes.length; i += 2) data.getUint16(i, endian),
    ]);
  } else {
    final start = startsWith([0xEF, 0xBB, 0xBF]) ? 3 : 0;
    text = utf8.decode(bytes.sublist(start), allowMalformed: true);
  }
  if (text.contains('\u0000') ||
      startsWith(latin1.encode('PK')) ||
      startsWith(latin1.encode('%PDF')) ||
      startsWith(latin1.encode(r'{\rtf'))) {
    throw const SkillFileProblem(
      "That isn't a plain text file. If it is a Word or PDF file, save it as "
      'plain text (.txt) and choose it again.',
    );
  }
  return text;
}

enum _Part { name, topics, challenges, levels, links }

const _questions = {
  'what skill do you want to learn': _Part.name,
  'which topics are inside this skill': _Part.topics,
  'which challenges do you want to beat': _Part.challenges,
  'how many levels do you want': _Part.levels,
  'where will you learn it': _Part.links,
};

/// Short forms, which need a colon so that a topic can have the same name.
const _labels = {
  'skill': _Part.name,
  'topics': _Part.topics,
  'challenges': _Part.challenges,
  'levels': _Part.levels,
  'links': _Part.links,
};

final _bullet = RegExp(r'^(?:[-*•–]|\d+[.)])\s+(?:\[[ xX]?\]\s*)?');
final _number = RegExp(r'^\d+[.)]\s*');
final _size = RegExp(
  r'\s*[(\[]\s*(easy|medium|hard)\s*[)\]]\s*$',
  caseSensitive: false,
);
final _link = RegExp(r'https?://\S+', caseSensitive: false);

/// Reads a filled-in skill file.
///
/// A file without any of the questions is read as a plain list of topics, and
/// the skill is called [fileName]. Throws a [SkillFileProblem] if something
/// needed is missing.
SkillAnswers parseSkillFile(String text, {String? fileName}) {
  final answers = {for (final part in _Part.values) part: <String>[]};
  final loose = <String>[];
  _Part? part;

  for (final raw in const LineSplitter().convert(text)) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    final heading = _heading(line);
    if (heading != null) {
      part = heading.part;
      if (heading.answer.isNotEmpty) answers[part]!.add(heading.answer);
      continue;
    }
    if (line == '#' || RegExp(r'^#+\s').hasMatch(line)) continue;
    final answer = line.replaceFirst(_bullet, '').trim();
    if (answer.isEmpty) continue;
    if (answer.length > _longestLine) {
      throw SkillFileProblem(
        'One line is very long: "${answer.substring(0, 40)}…". Please put '
        'each topic and challenge on a line of its own.',
      );
    }
    (part == null ? loose : answers[part]!).add(answer);
  }

  if (part == null) {
    answers[_Part.topics] = loose;
    final name = fileName
        ?.replaceFirst(RegExp(r'\.[^.]*$'), '')
        .replaceAll(RegExp('[_-]+'), ' ')
        .trim();
    if (name != null && name.isNotEmpty) answers[_Part.name] = [name];
  }

  final name = answers[_Part.name]!.firstOrNull;
  if (name == null) {
    throw const SkillFileProblem(
      'The name of the skill is missing. Write it under "What skill do you '
      'want to learn?".',
    );
  }
  if (name.length > longestSkillName) {
    throw const SkillFileProblem(
      'The name of the skill is too long. Please use at most $longestSkillName '
      'letters.',
    );
  }

  final topics = _unique(answers[_Part.topics]!, (t) => t);
  final challenges = _unique(
    [
      for (final c in answers[_Part.challenges]!)
        (
          text: c.replaceFirst(_size, ''),
          size: switch (_size.firstMatch(c)?[1]?.toLowerCase()) {
            null => null,
            final size => ChallengeSize.values.byName(size),
          },
        ),
    ].where((c) => c.text.isNotEmpty),
    (c) => c.text,
  );
  if (topics.isEmpty && challenges.isEmpty) {
    throw const SkillFileProblem(
      'There are no topics or challenges yet. Write at least one under its '
      'question. Lines that start with # are skipped.',
    );
  }
  if (topics.length + challenges.length > mostSkillItems) {
    throw const SkillFileProblem(
      'That is more than $mostSkillItems topics and challenges. Please split '
      'it into smaller skills.',
    );
  }

  return SkillAnswers(
    name: name,
    topics: topics,
    challenges: challenges,
    levels: _levels(answers[_Part.levels]!),
    resources: [
      for (final line in answers[_Part.links]!) ?_resource(line),
    ],
  );
}

({_Part part, String answer})? _heading(String line) {
  // "## Topics:" is fine too.
  final text = line.replaceFirst(RegExp(r'^#+\s*'), '');
  final question = _questions[plainText(text.replaceFirst(_number, ''))];
  if (question != null) return (part: question, answer: '');
  final colon = text.indexOf(':');
  if (colon < 0) return null;
  final part = _labels[text.substring(0, colon).trim().toLowerCase()];
  final answer = text.substring(colon + 1).trim();
  final fits = switch (part) {
    null => false,
    // These two have a short answer, which may be on the same line.
    _Part.name => !line.startsWith('#') || answer.isEmpty,
    _Part.levels => answer.isEmpty || int.tryParse(answer) != null,
    _ => answer.isEmpty,
  };
  return fits ? (part: part!, answer: answer) : null;
}

List<T> _unique<T>(Iterable<T> items, String Function(T) text) {
  final seen = <String>{};
  return [
    for (final i in items)
      if (seen.add(plainText(text(i)))) i,
  ];
}

int? _levels(List<String> lines) {
  if (lines.isEmpty) return null;
  final digits = RegExp(r'\d+').firstMatch(lines.first)?[0];
  final number = digits == null ? null : int.tryParse(digits);
  if (number == null || number < 1 || number > mostSkillLevels) {
    throw const SkillFileProblem(
      'The number of levels must be from 1 to $mostSkillLevels. You can also '
      'leave it empty.',
    );
  }
  return number;
}

/// A line with a web address. Anything else is left out.
Resource? _resource(String line) {
  final url = _link.firstMatch(line)?[0];
  final link = url == null ? null : Uri.tryParse(url);
  if (link == null || link.host.isEmpty) return null;
  final label = line
      .replaceFirst(url!, '')
      .replaceAll(RegExp(r'^[\s:(-]+|[\s:()-]+$'), '');
  return Resource(label.isEmpty ? link.host : label, url);
}
