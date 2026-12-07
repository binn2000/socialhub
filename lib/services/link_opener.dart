import 'package:url_launcher/url_launcher.dart';

/// How a web address is opened. Tests replace it, because the real one needs
/// the phone's browser.
typedef LinkLauncher = Future<bool> Function(Uri uri);

LinkLauncher linkLauncher = (uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

/// Opens [url] in the browser (or the app that handles it). Only http and
/// https are ever opened, never `javascript:`, `file:` or `intent:`; returns
/// false when it is refused or nothing can open it, so the caller can offer
/// to copy the link instead.
Future<bool> openExternalLink(String url) async {
  final uri = Uri.tryParse(url.trim());
  if (uri == null || !uri.hasAuthority || uri.host.isEmpty) return false;
  if (uri.scheme != 'http' && uri.scheme != 'https') return false;
  try {
    return await linkLauncher(uri);
  } catch (_) {
    return false;
  }
}
