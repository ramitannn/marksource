import 'dart:io';

/// The skill's name, which is also its slash command (`/marksource`).
const skillName = 'marksource';

/// The name it had before the rebrand. A copy this app wrote under that
/// name is replaced on the next install, so the two never sit side by side.
const legacySkillName = 'zettel-vault';

/// Whether [text] is a SKILL.md this app wrote, under either name.
bool _ours(String text) =>
    text.contains('name: $skillName\n') ||
    text.contains('name: $legacySkillName\n');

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
