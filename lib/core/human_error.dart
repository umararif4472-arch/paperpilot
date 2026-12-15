import 'package:flutter/foundation.dart';

/// The app's single error-display rule (v1.7.0): a raw exception —
/// above all a PlatformException — must NEVER reach the screen.
/// Errors this app throws itself carry short human messages and
/// pass through; platform/channel/OS noise is replaced by the
/// call site's plain fallback. The raw error always goes to the
/// debug log for diagnosis.
String humanError(
  Object error, {
  String fallback = 'Something went wrong. Please try again.',
}) {
  debugPrint('PaperPilot error: $error');
  final raw = error.toString();
  const noise = [
    'PlatformException',
    'GoogleSignInException',
    'FirebaseAuthException',
    'FirebaseException',
    'ExceptionCode',
    'clientConfigurationError',
    'MissingPluginException',
    'PdfCombinerException',
    'errno',
    'OS Error',
    'FileSystemException',
    'PathNotFoundException',
    'SocketException',
    'HandshakeException',
    'Null check operator',
    'LateInitializationError',
    'Bad state',
    'type \'',
    'is not a subtype',
  ];
  if (noise.any(raw.contains)) return fallback;
  final cleaned = raw.replaceFirst('Exception: ', '').trim();
  if (cleaned.isEmpty || cleaned.length > 160 || cleaned.contains('\n')) {
    return fallback;
  }
  return cleaned;
}
