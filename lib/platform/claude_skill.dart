import 'dart:io';

import 'package:marksource/core/ai_export.dart' show skillFileMarker;

/// The skill's name, which is also its slash command (`/ms`).
const skillName = 'ms';

/// The files of the skill in `~/.claude/skills/ms/` (texts from
/// `buildClaudeSkills`): SKILL.md routes and answers questions, each other
/// file is one mode, read only when used.
const skillFiles = [
  'SKILL.md',
  'add.md',
  'remember.md',
  'link.md',
  'tidy.md',
  'explain.md',
];

/// Skills this app installed under earlier names: /zettel-vault before the
/// rebrand, then /marksource and one skill per command. A copy this app
/// wrote is removed on the next install, so old and new never sit side by
/// side.
const legacySkillNames = [
  'zettel-vault',
  'marksource',
  'marksource-ai-add',
  'marksource-add',
  'marksource-connect',
  'marksource-organize',
  'marksource-explain',
  'marksource-fetch',
];

/// What each command is for, in the user's terms, with a command to try.
/// Shown in Settings > AI slipbox and in the guide; a test checks every
/// mode has one.
typedef SkillHelp = ({String name, String area, String does, String example});

const List<SkillHelp> skillHelp = [
  (
    name: skillName,
    area: 'Notes and AI slipbox',
    does:
        'Answers from your notes and AI slipbox: Claude searches with the '
        'words of your question and their variants, opens only what fits, '
        'names the notes it used and the gaps nothing covers. Claude may '
        'also use it on its own when a question touches what you saved.',
    example: '/ms what did I save about keying?',
  ),
  (
    name: '$skillName add',
    area: 'Notes',
    does:
        'Adds new notes: fleeting notes for your inbox (an idea, a summary, '
        'a file with a short summary of it), reference notes for the sources '
        'you read, and drafts of literature and permanent notes. Drafts wait '
        'at the top of the Inbox; you review each one and save it yourself.',
    example: '/ms add the key points of files/chapter-3.pdf',
  ),
  (
    name: '$skillName remember',
    area: 'AI slipbox',
    does:
        'Suggests new AI slipbox entries: facts to look up, rules for how '
        'Claude should work, things about you or your projects. They wait '
        'at the top of the AI slipbox; nothing changes until you accept.',
    example: '/ms remember I prefer British spelling in every document',
  ),
  (
    name: '$skillName link',
    area: 'Notes and AI slipbox',
    does:
        'Finds notes, or AI slipbox entries, that belong together and '
        'proposes each link with a one-line reason, up to 10 at a time. You '
        'approve, reword or drop each one; only approved links are made. '
        'With nothing named it starts with the least connected.',
    example: '/ms link Calculus/Limits',
  ),
  (
    name: '$skillName tidy',
    area: 'Notes and AI slipbox',
    does:
        'Organises and edits notes and the AI slipbox: folders, keywords, '
        "colours, titles, any note's text, reference details, and deleting. "
        'Shows a plan first and changes nothing until you approve; the old '
        'version of each note is kept in Capture/done.',
    example: '/ms tidy the AI slipbox',
  ),
  (
    name: '$skillName explain',
    area: 'Notes and AI slipbox',
    does:
        'Explains a note or AI entry in plain words: what it claims, any '
        'maths step by step, what it links to and why. Read only. With '
        'nothing named it gives an overview of the slipbox.',
    example: '/ms explain the chain rule note',
  ),
];

/// Whether [text] is a skill file this app wrote, under any of its names.
bool _ours(String text) =>
    text.startsWith(skillFileMarker) ||
    [skillName, ...legacySkillNames].any((n) => text.contains('name: $n\n'));

Directory? _skillsDir() {
  final home = Platform.isWindows
      ? Platform.environment['USERPROFILE']
      : Platform.environment['HOME'];
  if (home == null || home.isEmpty) return null;
  final sep = Platform.pathSeparator;
  return Directory('$home$sep.claude${sep}skills');
}

File _in(Directory skills, String name, String file) {
  final sep = Platform.pathSeparator;
  return File('${skills.path}$sep$name$sep$file');
}

/// Where Claude Code looks for the skill: `~/.claude/skills/ms/<file>` for
/// each of [skillFiles]. Null if there is no home folder.
Map<String, File>? claudeSkillFiles() {
  final skills = _skillsDir();
  if (skills == null) return null;
  return {for (final f in skillFiles) f: _in(skills, skillName, f)};
}

/// The SKILL.md of every earlier name in [legacySkillNames].
List<File> legacySkillFiles() {
  final skills = _skillsDir();
  if (skills == null) return const [];
  return [for (final n in legacySkillNames) _in(skills, n, 'SKILL.md')];
}

bool _oursOn(File f) {
  try {
    return f.existsSync() && _ours(f.readAsStringSync());
  } on FileSystemException {
    return false;
  }
}

/// One status for the whole skill: [SkillStatus.foreign] when any file is
/// not ours (that one is left alone), current only when all are and no old
/// copy of ours is left, missing only when none is installed and no old
/// copy exists.
SkillStatus skillsStatus(
  Map<String, File> files,
  Map<String, String> expected, {
  List<File> legacy = const [],
}) {
  final all = [
    for (final MapEntry(key: name, value: f) in files.entries)
      skillStatus(f, expected[name] ?? ''),
  ];
  if (all.contains(SkillStatus.foreign)) return SkillStatus.foreign;
  if (legacy.any(_oursOn)) return SkillStatus.stale;
  if (all.every((s) => s == SkillStatus.current)) return SkillStatus.current;
  if (all.every((s) => s == SkillStatus.missing)) return SkillStatus.missing;
  return SkillStatus.stale;
}

/// Installs every file in [texts] (file name -> text) to [files], leaving
/// alone any file this app did not write, then removes the old copies in
/// [legacy] this app wrote (their folders too, once empty). Returns the
/// problems, one per line, or null when all were written.
String? installClaudeSkills(
  Map<String, File> files,
  Map<String, String> texts, {
  List<File> legacy = const [],
}) {
  final problems = <String>[];
  for (final MapEntry(key: name, value: text) in texts.entries) {
    final file = files[name];
    if (file == null) continue;
    final error = installClaudeSkill(file, text);
    if (error != null) problems.add(error);
  }
  for (final old in legacy) {
    try {
      if (!_oursOn(old)) continue;
      old.deleteSync();
      if (old.parent.listSync().isEmpty) old.parent.deleteSync();
    } on FileSystemException {
      // The new skill is in place; a leftover old one only duplicates it.
    }
  }
  return problems.isEmpty ? null : problems.join('\n');
}

/// Whether a skill file is what this slipbox would install.
enum SkillStatus {
  /// Not there: /ms does not exist in Claude Code.
  missing,

  /// Installed, pointing at this slipbox, current text.
  current,

  /// Made by this app, but for another slipbox, an older version or under
  /// an old name.
  stale,

  /// A file this app did not write; never overwritten.
  foreign,
}

SkillStatus skillStatus(File file, String expected) {
  try {
    if (!file.existsSync()) return SkillStatus.missing;
    final text = file.readAsStringSync();
    if (!_ours(text)) return SkillStatus.foreign;
    return text == expected ? SkillStatus.current : SkillStatus.stale;
  } on FileSystemException {
    return SkillStatus.missing;
  }
}

/// Writes [text] to [file]. Only replaces a file this app wrote before;
/// anything else there is left alone. Returns an error message, or null on
/// success.
String? installClaudeSkill(File file, String text) {
  try {
    if (file.existsSync() && !_ours(file.readAsStringSync())) {
      return '${file.path} already exists and was not made by this app, so '
          'it was left alone.';
    }
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(text);
  } on FileSystemException catch (e) {
    return 'Could not write ${file.path}: ${e.message}';
  }
  return null;
}
