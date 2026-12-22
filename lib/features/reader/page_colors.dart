import 'package:material_ui/material_ui.dart';

/// Paper and ink for a book page.
@immutable
class PageColors {
  const PageColors(this.background, this.text);

  final Color background;
  final Color text;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'background': background.toARGB32(),
    'text': text.toARGB32(),
  };

  /// [fallback] when [json] is missing or malformed.
  static PageColors fromJson(Object? json, PageColors fallback) {
    if (json case {
      'background': final int background,
      'text': final int text,
    }) {
      return PageColors(Color(background), Color(text));
    }
    return fallback;
  }

  /// WCAG contrast ratio between ink and paper (1 to 21).
  double get contrast {
    final double a = background.computeLuminance() + 0.05;
    final double b = text.computeLuminance() + 0.05;
    return a > b ? a / b : b / a;
  }

  @override
  bool operator ==(Object other) =>
      other is PageColors &&
      other.background == background &&
      other.text == text;

  @override
  int get hashCode => Object.hash(background, text);

  static const PageColors cream = PageColors(
    Color(0xFFFBF3DF),
    Color(0xFF2E2518),
  );
  static const PageColors dimCream = PageColors(
    Color(0xFFBDB29A),
    Color(0xFF241D12),
  );
  static const PageColors white = PageColors(
    Color(0xFFFFFFFF),
    Color(0xFF1A1A1A),
  );
  static const PageColors sepia = PageColors(
    Color(0xFFF4ECD8),
    Color(0xFF4A3B2A),
  );
  static const PageColors coffee = PageColors(
    Color(0xFF2A2118),
    Color(0xFFE8DCC4),
  );
  static const PageColors night = PageColors(
    Color(0xFF121212),
    Color(0xFFECECEC),
  );

  /// Built-in choices, offered for both light and dark mode.
  static const Map<String, PageColors> presets = <String, PageColors>{
    'Cream': cream,
    'Dim cream': dimCream,
    'White': white,
    'Sepia': sepia,
    'Coffee': coffee,
    'Night': night,
  };
}
