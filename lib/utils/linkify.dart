/// A piece of message text: plain, or a web address that can be opened.
class LinkSegment {
  final String value;
  final bool isLink;

  const LinkSegment(this.value, {this.isLink = false});

  @override
  bool operator ==(Object other) =>
      other is LinkSegment && other.value == value && other.isLink == isLink;

  @override
  int get hashCode => Object.hash(value, isLink);

  @override
  String toString() => isLink ? 'link($value)' : 'text($value)';
}

final _urlPattern = RegExp(r'''https?://[^\s<>"'`]+''', caseSensitive: false);
final _trailing = RegExp(r'[.,;:!?)\]}»”’…]+$');
final _trailingNoParen = RegExp(r'[.,;:!?\]}»”’…]+$');

int _count(String text, String char) => char.allMatches(text).length;

/// Splits text into plain parts and http(s) links. Same rules as the web's
/// `splitLinks`: only http and https, a trailing full stop or bracket stays
/// outside the link (except the ")" of an address like Wikipedia's), and a
/// host needs a dot (or is `localhost`).
List<LinkSegment> splitLinks(String text) {
  final segments = <LinkSegment>[];
  var last = 0;
  for (final match in _urlPattern.allMatches(text)) {
    var url = match.group(0)!;
    var trimmed = url.replaceFirst(_trailing, '');
    if (url.endsWith(')') && _count(trimmed, '(') > _count(trimmed, ')')) {
      trimmed = url.replaceFirst(_trailingNoParen, '');
    }
    url = trimmed;
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasAuthority) continue;
    if (!uri.host.contains('.') && uri.host != 'localhost') continue;
    if (match.start > last) {
      segments.add(LinkSegment(text.substring(last, match.start)));
    }
    segments.add(LinkSegment(url, isLink: true));
    last = match.start + url.length;
  }
  if (last < text.length) segments.add(LinkSegment(text.substring(last)));
  return segments;
}
