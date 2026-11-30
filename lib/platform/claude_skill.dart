import 'dart:io';

/// Where Claude Code looks for personal skills:
/// `~/.claude/skills/zettel-vault/SKILL.md`. Null if no home folder.
File? claudeSkillFile() {
  final home = Platform.isWindows
      ? Platform.environment['USERPROFILE']
      : Platform.environment['HOME'];
  if (home == null || home.isEmpty) return null;
  final sep = Platform.pathSeparator;
  return File('$home$sep.claude${sep}skills${sep}zettel-vault${sep}SKILL.md');
}

/// Whether the skill in [file] is what this slipbox would install.
enum SkillStatus {
  /// No SKILL.md: /zettel-vault does not exist in Claude Code.
  missing,

  /// Installed, pointing at this slipbox, current text.
  current,

  /// Made by this app, but for another slipbox or an older version.
  stale,

  /// A SKILL.md this app did not write; never overwritten.
  foreign,
}

SkillStatus skillStatus(File file, String expected) {
  try {
    if (!file.existsSync()) return SkillStatus.missing;
    final text = file.readAsStringSync();
    if (!text.contains('name: zettel-vault')) return SkillStatus.foreign;
    return text == expected ? SkillStatus.current : SkillStatus.stale;
  } on FileSystemException {
    return SkillStatus.missing;
  }
}

/// Writes [text] to [file] (the skill). Only replaces a file this app wrote
/// before (it names itself zettel-vault); anything else there is left
/// alone. Returns an error message, or null on success.
String? installClaudeSkill(File file, String text) {
  try {
    if (file.existsSync() &&
        !file.readAsStringSync().contains('name: zettel-vault')) {
      return '${file.path} already exists and was not made by this app, so '
          'it was left alone.';
    }
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(text);
    return null;
  } on FileSystemException catch (e) {
    return 'Could not write ${file.path}: ${e.message}';
  }
}
