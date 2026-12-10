import 'dart:io';

/// The skill's name, which is also its slash command (`/marksource`).
const skillName = 'marksource';

/// The name it had before the rebrand. A copy this app wrote under that
/// name is replaced on the next install, so the two never sit side by side.
const legacySkillName = 'zettel-vault';

/// Every skill the app installs (texts from `buildClaudeSkills`). AI
/// slipbox: /marksource (lookup) and /marksource-ai-add. Notes: add,
/// connect, organize, explain and fetch.
const skillNames = [
  skillName,
  'marksource-ai-add',
  'marksource-add',
  'marksource-connect',
  'marksource-organize',
  'marksource-explain',
  'marksource-fetch',
];

/// What each command is for, in the user's terms, with a command to try.
/// Shown in Settings > AI slipbox and in the guide; a test checks every
/// name in [skillNames] has one.
typedef SkillHelp = ({String name, String area, String does, String example});

const List<SkillHelp> skillHelp = [
  (
    name: skillName,
    area: 'AI slipbox',
    does:
        'Answers from your AI slipbox. Claude reads the short index, opens '
        'only the entries that fit and names the ones it used. Claude may '
        'also use it on its own when a question touches what you saved.',
    example: '/marksource what did I save about keying?',
  ),
  (
    name: 'marksource-ai-add',
    area: 'AI slipbox',
    does:
        'Suggests new AI slipbox entries: facts to look up, rules for how '
        'Claude should work, things about you or your projects. They wait '
        'at the top of the AI slipbox; nothing changes until you accept.',
    example: '/marksource-ai-add I prefer British spelling in every document',
  ),
  (
    name: 'marksource-add',
    area: 'Notes',
    does:
        'Adds new notes: fleeting notes for your inbox (an idea, a summary, '
        'a file with a short summary of it), reference notes for the sources '
        'you read, and drafts of literature and permanent notes. Drafts wait '
        'at the top of the Inbox; you review each one and save it yourself.',
    example: '/marksource-add the key points of files/chapter-3.pdf',
  ),
  (
    name: 'marksource-connect',
    area: 'Notes and AI slipbox',
    does:
        'Finds notes, or AI slipbox entries, that belong together and '
        'proposes each link with a one-line reason, up to 10 at a time. You '
        'approve, reword or drop each one; only approved links are made. '
        'With nothing named it starts with the least connected.',
    example: '/marksource-connect Calculus/Limits',
  ),
  (
    name: 'marksource-organize',
    area: 'Notes and AI slipbox',
    does:
        'Organises and edits notes and the AI slipbox: folders, keywords, '
        "colours, titles, any note's text, reference details, and deleting. "
        'Shows a plan first and changes nothing until you approve; the old '
        'version of each note is kept in Capture/done.',
    example: '/marksource-organize tidy the AI slipbox',
  ),
  (
    name: 'marksource-explain',
    area: 'Notes and AI slipbox',
    does:
        'Explains a note or AI entry in plain words: what it claims, any '
        'maths step by step, what it links to and why. Read only. With '
        'nothing named it gives an overview of the slipbox.',
    example: '/marksource-explain the chain rule note',
  ),
  (
    name: 'marksource-fetch',
    area: 'Notes and AI slipbox',
    does:
        'Gathers what your notes and AI slipbox hold on a topic: a summary, '
        'the notes it came from, and the gaps nothing covers yet. Read only.',
    example: '/marksource-fetch integration by parts',
  ),
];

/// Whether [text] is a SKILL.md this app wrote, under any of its names.
bool _ours(String text) =>
    [...skillNames, legacySkillName].any((n) => text.contains('name: $n\n'));

File? _skillFile(String name) {
  final home = Platform.isWindows
      ? Platform.environment['USERPROFILE']
      : Platform.environment['HOME'];
  if (home == null || home.isEmpty) return null;
  final sep = Platform.pathSeparator;
  return File('$home$sep.claude${sep}skills$sep$name${sep}SKILL.md');
}

/// Where Claude Code looks for personal skills:
/// `~/.claude/skills/marksource/SKILL.md`. Null if no home folder.
File? claudeSkillFile() => _skillFile(skillName);

/// The pre-rebrand copy, `~/.claude/skills/zettel-vault/SKILL.md`.
File? legacySkillFile() => _skillFile(legacySkillName);

/// `~/.claude/skills/<name>/SKILL.md` for each of [skillNames]; null when
/// there is no home folder.
Map<String, File>? claudeSkillFiles() {
  final files = <String, File>{};
  for (final name in skillNames) {
    final f = _skillFile(name);
    if (f == null) return null;
    files[name] = f;
  }
  return files;
}

/// One status for the whole set: [SkillStatus.foreign] when any file is
/// not ours (that one is left alone), current only when all are, missing
/// only when none is installed (and no old-name copy exists).
SkillStatus skillsStatus(
  Map<String, File> files,
  Map<String, String> expected, {
  File? legacy,
}) {
  final all = [
    for (final name in skillNames)
      if (files[name] case final f?)
        skillStatus(
          f,
          expected[name] ?? '',
          legacy: name == skillName ? legacy : null,
        ),
  ];
  if (all.contains(SkillStatus.foreign)) return SkillStatus.foreign;
  if (all.every((s) => s == SkillStatus.current)) return SkillStatus.current;
  if (all.every((s) => s == SkillStatus.missing)) return SkillStatus.missing;
  return SkillStatus.stale;
}

/// Installs every skill in [texts] (name -> SKILL.md text) to [files],
/// leaving alone any file this app did not write. Returns the problems, one
/// per line, or null when all were written.
String? installClaudeSkills(
  Map<String, File> files,
  Map<String, String> texts, {
  File? legacy,
}) {
  final problems = <String>[];
  for (final MapEntry(key: name, value: text) in texts.entries) {
    final file = files[name];
    if (file == null) continue;
    final error = installClaudeSkill(
      file,
      text,
      legacy: name == skillName ? legacy : null,
    );
    if (error != null) problems.add(error);
  }
  return problems.isEmpty ? null : problems.join('\n');
}

/// Whether the skill in [file] is what this slipbox would install.
enum SkillStatus {
  /// No SKILL.md: /marksource does not exist in Claude Code.
  missing,

  /// Installed, pointing at this slipbox, current text.
  current,

  /// Made by this app, but for another slipbox, an older version or under
  /// the old name (/zettel-vault).
  stale,

  /// A SKILL.md this app did not write; never overwritten.
  foreign,
}

/// [legacy] is the old-name copy: when only that one exists, the skill is
/// [SkillStatus.stale], so Settings offers Update rather than Install.
SkillStatus skillStatus(File file, String expected, {File? legacy}) {
  try {
    if (!file.existsSync()) {
      final old = legacy;
      return old != null && old.existsSync() && _ours(old.readAsStringSync())
          ? SkillStatus.stale
          : SkillStatus.missing;
    }
    final text = file.readAsStringSync();
    if (!_ours(text)) return SkillStatus.foreign;
    return text == expected ? SkillStatus.current : SkillStatus.stale;
  } on FileSystemException {
    return SkillStatus.missing;
  }
}

/// Writes [text] to [file] (the skill). Only replaces a file this app wrote
/// before; anything else there is left alone. Then removes [legacy], the
/// old-name copy, if this app wrote it (its folder too, once empty).
/// Returns an error message, or null on success.
String? installClaudeSkill(File file, String text, {File? legacy}) {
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
  try {
    final old = legacy;
    if (old != null && old.existsSync() && _ours(old.readAsStringSync())) {
      old.deleteSync();
      if (old.parent.listSync().isEmpty) old.parent.deleteSync();
    }
  } on FileSystemException {
    // The new skill is in place; a leftover old one only duplicates it.
  }
  return null;
}
