import 'dart:math';

import 'skill.dart';
import 'skill_file.dart';

/// Puts the topics and challenges of [answers] into levels.
///
/// - Topics keep their order and are spread evenly.
/// - Challenges go from easy to hard. One without a size is placed by the topic
///   it names, or else by where it is in the list.
/// - A challenge never comes before a topic that it names.
/// - Every level has something in it, and a level without a challenge gets a
///   simple one about its own topics.
Skill planSkill(SkillAnswers answers, {required String id}) {
  final topics = answers.topics;
  final challenges = answers.challenges;
  final count = _levelCount(answers);

  final levelTopics = [for (var i = 0; i < count; i++) <String>[]];
  int topicLevel(int i) => i * count ~/ topics.length;
  for (final (i, topic) in topics.indexed) {
    levelTopics[topicLevel(i)].add(topic);
  }

  final words = [for (final t in topics) _words(t)];

  /// The position of the last topic that the challenge names, or null.
  int? namedTopic(String challenge) {
    final said = _words(challenge);
    final last = words.lastIndexWhere(
      (w) => w.isNotEmpty && said.containsAll(w),
    );
    return last < 0 ? null : last;
  }

  /// From 0, the start of the skill, to 2, the end.
  double place(int i, int length) => length < 2 ? 1 : 2 * i / (length - 1);

  final sorted = [
    for (final (i, c) in challenges.indexed)
      (
        challenge: c,
        topic: namedTopic(c.text),
        position: i,
        place: switch ((c.size, namedTopic(c.text))) {
          (final size?, _) => size.index.toDouble(),
          (_, final topic?) => place(topic, topics.length),
          _ => place(i, challenges.length),
        },
      ),
  ]..sort((a, b) {
      final byPlace = a.place.compareTo(b.place);
      return byPlace != 0 ? byPlace : a.position.compareTo(b.position);
    });

  final levelChallenges = [
    for (var i = 0; i < count; i++) <({String text, ChallengeSize? size})>[],
  ];
  for (final (i, c) in sorted.indexed) {
    // Rounded up, so that the last challenge is always in the last level.
    final even = ((i + 1) * count / sorted.length).ceil() - 1;
    final topic = c.topic;
    final level = topic == null ? even : max(even, topicLevel(topic));
    levelChallenges[level].add(c.challenge);
  }

  var next = 0;
  SkillItem item(String text, {bool challenge = false, ChallengeSize? size}) =>
      SkillItem(
        id: '${next++}',
        text: text,
        isChallenge: challenge,
        size: size,
      );

  return Skill(
    id: id,
    name: answers.name,
    resources: answers.resources,
    levels: [
      for (var i = 0; i < count; i++)
        if (levelTopics[i].isNotEmpty || levelChallenges[i].isNotEmpty)
          SkillLevel([
            for (final t in levelTopics[i]) item(t),
            for (final c in levelChallenges[i])
              item(c.text, challenge: true, size: c.size),
            if (levelChallenges[i].isEmpty)
              item(_ownChallenge(levelTopics[i]), challenge: true),
          ]),
    ],
  );
}

/// About 4 topics or 2 challenges for each level, unless the user chose. Never
/// more levels than there is something for.
int _levelCount(SkillAnswers answers) {
  final topics = answers.topics.length;
  final challenges = answers.challenges.length;
  final wanted = answers.levels ??
      min(10, max((topics / 4).ceil(), (challenges / 2).ceil()));
  return wanted.clamp(1, max(topics, challenges));
}

String _ownChallenge(List<String> topics) => topics.length == 1
    ? 'Show someone what you can do with "${topics.single}"'
    : 'Make or do one thing that uses "${topics.first}" and "${topics.last}"';

/// Words that say nothing about the topic.
const _small = {
  'a', 'an', 'and', 'at', 'by', 'for', 'from', 'in', 'it', 'of', 'on', 'or', //
  'the', 'to', 'with', 'your',
};

/// Without a plural "s", so that "chord" and "chords" are the same.
Set<String> _words(String text) => {
      for (final word in plainText(text).split(RegExp('[ /&]+')))
        if (word.isNotEmpty && !_small.contains(word))
          word.length > 3 && word.endsWith('s') && !word.endsWith('ss')
              ? word.substring(0, word.length - 1)
              : word,
    };
