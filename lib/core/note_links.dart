// Inline note links in a body: `[text](note:<id>)`. Clicking one opens the
// note. In literature and permanent notes the connection itself is a
// reasoned `Link` in the vault, created when the inline link is inserted.
// In fleeting notes they are drafts with no `Link`: promotion offers each
// one in the link picker, where it needs a reason. The body syntax never
// creates or removes a `Link`.

const noteLinkScheme = 'note';

/// `[text](note:id)`, with brackets in [text] escaped so they cannot end
/// the link early.
String noteLinkMarkdown(String text, String id) {
  final t = text.trim().replaceAll('[', r'\[').replaceAll(']', r'\]');
  return '[$t]($noteLinkScheme:$id)';
}

/// The note id in a `note:<id>` link target, or null for any other target.
String? noteIdOf(String href) {
  const prefix = '$noteLinkScheme:';
  if (!href.startsWith(prefix)) return null;
  final id = href.substring(prefix.length).trim();
  return id.isEmpty ? null : id;
}

final _target = RegExp(r'\]\(note:([^)\s]+)\)');

/// Ids of the notes [body] links to inline, first appearance first, no
/// repeats. Promote offers these as links to give a reason for.
List<String> noteLinkIds(String body) =>
    {for (final m in _target.allMatches(body)) m[1]!}.toList();
