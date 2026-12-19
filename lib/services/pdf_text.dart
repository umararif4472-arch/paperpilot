import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Embedded-text extraction for PDFs (v1.13.2), pure Dart.
///
/// Why this exists: AI Study previously read PDFs only from the
/// OCR snippet stored at import (first 2 pages, capped), so most
/// lecture PDFs failed with "not enough readable text" even though
/// the PDF itself contains perfect text. This extractor inflates
/// FlateDecode content streams and pulls the strings shown by the
/// Tj / TJ / ' / " text operators.
///
/// Honest limits: PDFs whose fonts use custom encodings without a
/// usable ToUnicode map can yield garbled glyphs. [looksReadable]
/// detects that so callers can fall back to OCR instead of feeding
/// garbage to the AI. Scanned/image-only PDFs return ''.
String extractPdfText(Uint8List bytes, {int maxChars = 60000}) {
  // latin1 keeps a 1:1 byte<->char mapping so offsets stay valid.
  final raw = latin1.decode(bytes, allowInvalid: true);
  final out = StringBuffer();
  var searchFrom = 0;
  while (out.length < maxChars) {
    final streamStart = raw.indexOf('stream', searchFrom);
    if (streamStart < 0) break;
    var dataStart = streamStart + 'stream'.length;
    // Skip the EOL after the `stream` keyword (\r\n or \n).
    if (dataStart < raw.length && raw[dataStart] == '\r') dataStart++;
    if (dataStart < raw.length && raw[dataStart] == '\n') dataStart++;
    final streamEnd = raw.indexOf('endstream', dataStart);
    if (streamEnd < 0) break;
    searchFrom = streamEnd + 'endstream'.length;

    // The dictionary just before `stream` says how it is encoded.
    final dictStart = raw.lastIndexOf('<<', streamStart);
    final dict = dictStart >= 0 ? raw.substring(dictStart, streamStart) : '';
    // Image XObjects and font files are not content streams.
    if (dict.contains('/Image') ||
        dict.contains('/FontFile') ||
        dict.contains('/ObjStm') ||
        dict.contains('/XRef')) {
      continue;
    }
    var data = bytes.sublist(dataStart, streamEnd);
    // Trim trailing EOL that belongs to the endstream marker.
    while (data.isNotEmpty && (data.last == 0x0A || data.last == 0x0D)) {
      data = data.sublist(0, data.length - 1);
    }
    String content;
    if (dict.contains('FlateDecode')) {
      try {
        content = latin1.decode(ZLibDecoder().convert(data));
      } catch (_) {
        continue; // corrupt / unsupported stream: skip, never crash
      }
    } else if (dict.contains('Decode')) {
      continue; // DCT/JBIG2/etc: not text we can read
    } else {
      content = latin1.decode(data, allowInvalid: true);
    }
    if (!content.contains('BT')) continue; // not a text content stream
    out.writeln(_textFromContentStream(content));
  }
  // Content streams position every word/line separately, so
  // line breaks carry no paragraph meaning; flatten whitespace
  // (AI prompts and Smart Notes both read this as plain prose).
  return out.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// True when extracted text looks like real words rather than
/// glyph-code garbage from a custom-encoded font.
bool pdfTextLooksReadable(String text) {
  final trimmed = text.trim();
  if (trimmed.length < 40) return trimmed.isNotEmpty;
  var letters = 0;
  var printable = 0;
  for (final unit in trimmed.codeUnits) {
    final isLetter =
        (unit >= 0x41 && unit <= 0x5A) || (unit >= 0x61 && unit <= 0x7A);
    if (isLetter) letters++;
    if (unit >= 0x20 && unit < 0x7F) printable++;
  }
  final letterRatio = letters / trimmed.length;
  final printableRatio = printable / trimmed.length;
  // Real lecture text is mostly letters + spaces; glyph garbage is
  // heavy on symbols/control-ish characters and short fragments.
  final words = trimmed.split(RegExp(r'\s+')).where((w) => w.length >= 3);
  return printableRatio > 0.92 && letterRatio > 0.45 && words.length >= 8;
}

String _textFromContentStream(String content) {
  final out = StringBuffer();
  var i = 0;
  // Token scan: literal strings (...), hex strings <...>, arrays
  // [...] (for TJ), and the operators that show text.
  String? pendingString;
  List<String>? pendingArray;
  while (i < content.length) {
    final ch = content[i];
    if (ch == '(') {
      final parsed = _parseLiteralString(content, i);
      pendingString = parsed.$1;
      pendingArray = null;
      i = parsed.$2;
    } else if (ch == '<' && i + 1 < content.length && content[i + 1] != '<') {
      final end = content.indexOf('>', i);
      if (end < 0) break;
      pendingString = _decodeHexString(content.substring(i + 1, end));
      pendingArray = null;
      i = end + 1;
    } else if (ch == '[') {
      final parsed = _parseArray(content, i);
      pendingArray = parsed.$1;
      pendingString = null;
      i = parsed.$2;
    } else if (_isDelimiter(ch)) {
      i++;
    } else {
      // A word: number, name (/F1), or operator (Tj, TJ, Td, ...).
      var j = i;
      while (j < content.length && !_isDelimiter(content[j])) {
        j++;
      }
      final word = content.substring(i, j);
      i = j;
      switch (word) {
        case 'Tj':
        case "'":
        case '"':
          if (pendingString != null) out.write(pendingString);
          if (word != 'Tj') out.write('\n');
          pendingString = null;
        case 'TJ':
          if (pendingArray != null) out.write(pendingArray.join());
          pendingArray = null;
        case 'Td':
        case 'TD':
        case 'T*':
        case 'ET':
          out.write('\n');
        default:
          // Numbers/names between a string and its operator are
          // operands; keep pending values. Other operators clear.
          if (!RegExp(r'^-?\d+(\.\d+)?$').hasMatch(word) &&
              !word.startsWith('/')) {
            pendingString = null;
            pendingArray = null;
          }
      }
    }
  }
  return out.toString();
}

bool _isDelimiter(String ch) =>
    ch == ' ' ||
    ch == '\n' ||
    ch == '\r' ||
    ch == '\t' ||
    ch == '\f' ||
    ch == '\x00';

/// Parses a PDF literal string starting at '('; returns the decoded
/// text and the index just past the closing ')'.
(String, int) _parseLiteralString(String s, int start) {
  final out = StringBuffer();
  var depth = 1;
  var i = start + 1;
  while (i < s.length && depth > 0) {
    final ch = s[i];
    if (ch == '\\' && i + 1 < s.length) {
      final next = s[i + 1];
      switch (next) {
        case 'n':
          out.write('\n');
          i += 2;
        case 'r':
          out.write('\r');
          i += 2;
        case 't':
          out.write('\t');
          i += 2;
        case '(':
        case ')':
        case '\\':
          out.write(next);
          i += 2;
        case '\n':
          i += 2; // line continuation
        case '\r':
          i += 2;
          if (i < s.length && s[i] == '\n') i++;
        default:
          if (RegExp(r'[0-7]').hasMatch(next)) {
            var octal = next;
            var k = i + 2;
            while (k < s.length &&
                octal.length < 3 &&
                RegExp(r'[0-7]').hasMatch(s[k])) {
              octal += s[k];
              k++;
            }
            out.writeCharCode(int.parse(octal, radix: 8) & 0xFF);
            i = k;
          } else {
            out.write(next);
            i += 2;
          }
      }
    } else if (ch == '(') {
      depth++;
      out.write(ch);
      i++;
    } else if (ch == ')') {
      depth--;
      if (depth > 0) out.write(ch);
      i++;
    } else {
      out.write(ch);
      i++;
    }
  }
  return (out.toString(), i);
}

String _decodeHexString(String hex) {
  final cleaned = hex.replaceAll(RegExp(r'\s+'), '');
  if (cleaned.isEmpty) return '';
  final padded = cleaned.length.isOdd ? '${cleaned}0' : cleaned;
  final bytes = <int>[];
  for (var i = 0; i + 1 < padded.length; i += 2) {
    bytes.add(int.tryParse(padded.substring(i, i + 2), radix: 16) ?? 0);
  }
  // UTF-16BE with BOM is common for hex strings.
  if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
    final units = <int>[];
    for (var i = 2; i + 1 < bytes.length; i += 2) {
      units.add((bytes[i] << 8) | bytes[i + 1]);
    }
    return String.fromCharCodes(units);
  }
  return latin1.decode(bytes, allowInvalid: true);
}

/// Parses a TJ array: strings interleaved with kerning numbers.
/// A large negative adjustment is a word gap, so a space is kept.
(List<String>, int) _parseArray(String s, int start) {
  final parts = <String>[];
  var i = start + 1;
  while (i < s.length && s[i] != ']') {
    final ch = s[i];
    if (ch == '(') {
      final parsed = _parseLiteralString(s, i);
      parts.add(parsed.$1);
      i = parsed.$2;
    } else if (ch == '<' && i + 1 < s.length && s[i + 1] != '<') {
      final end = s.indexOf('>', i);
      if (end < 0) break;
      parts.add(_decodeHexString(s.substring(i + 1, end)));
      i = end + 1;
    } else if (_isDelimiter(ch)) {
      i++;
    } else {
      var j = i;
      while (j < s.length && !_isDelimiter(s[j]) && s[j] != ']') {
        j++;
      }
      final number = double.tryParse(s.substring(i, j));
      if (number != null && number < -120) parts.add(' ');
      i = j;
    }
  }
  return (parts, i < s.length ? i + 1 : i);
}
