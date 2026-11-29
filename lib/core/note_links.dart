// Inline note links in a body: `[text](note:<id>)`. Clicking one opens the
// note. They are only a way to place a link in the text: the connection
// itself is always a reasoned `Link` in the vault, created when the inline
// link is inserted. The body syntax never creates or removes a `Link`.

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
