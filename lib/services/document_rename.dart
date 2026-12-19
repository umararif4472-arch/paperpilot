/// Pure rename rules for library documents (v1.13.2).
///
/// The user edits the name stem; the original extension is always
/// preserved so a PDF can never be renamed into a ".docx" that no
/// viewer can open. Path separators and filesystem-hostile
/// characters are rejected with a human message, never silently
/// stripped (silent changes confuse people about what saved).
class DocumentRename {
  static const int maxStemLength = 120;

  static final RegExp _forbidden = RegExp(r'[/\\:*?"<>|\x00-\x1F]');

  /// Name without its final extension ("Lecture 5.pdf" -> "Lecture 5").
  /// A leading dot (".hidden") is not treated as an extension.
  static String stemOf(String name) {
    final dot = name.lastIndexOf('.');
    return dot > 0 ? name.substring(0, dot) : name;
  }

  /// Extension including the dot, exactly as written (".PDF"), or ''.
  static String extensionOf(String name) {
    final dot = name.lastIndexOf('.');
    return dot > 0 ? name.substring(dot) : '';
  }

  /// Validates [input] as the new name for a document currently
  /// called [currentName] and returns the full new file name with
  /// the original extension preserved. Throws [Exception] with a
  /// short human message when the name is not usable.
  static String validatedFileName(String currentName, String input) {
    var stem = input.trim();
    final ext = extensionOf(currentName);
    // Accept the user typing the extension too ("Notes.pdf"),
    // but never let them change it ("Notes.docx" on a PDF keeps
    // the typed stem and the real .pdf extension is re-applied
    // only when what they typed matches; otherwise the whole
    // typed text is the stem, dots included).
    if (ext.isNotEmpty &&
        stem.toLowerCase().endsWith(ext.toLowerCase()) &&
        stem.length > ext.length) {
      stem = stem.substring(0, stem.length - ext.length).trim();
    }
    if (stem.isEmpty) {
      throw Exception('Name cannot be empty.');
    }
    if (stem == '.' || stem == '..') {
      throw Exception('That name cannot be used. Please choose another.');
    }
    if (_forbidden.hasMatch(stem)) {
      throw Exception('Name cannot contain / \\ : * ? " < > or |.');
    }
    if (stem.length > maxStemLength) {
      throw Exception('Name is too long (max $maxStemLength characters).');
    }
    // Trailing dots/spaces are stripped by some filesystems and
    // would make the saved name differ from what was typed.
    if (stem.endsWith('.')) {
      throw Exception('Name cannot end with a dot.');
    }
    return '$stem$ext';
  }
}
