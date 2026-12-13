import 'package:flutter/material.dart';

/// Colors from the Hoop Finder concept art (version A).
class HF {
  static const bg = Color(0xFF0E1116);
  static const ink = Color(0xFFEEF1F5);
  static const muted = Color(0xFF8A94A3);
  static const card = Color(0xFF171C24);
  static const sheet = Color(0xFF141922);
  static const line = Color(0xFF262D38);
  static const orange = Color(0xFFFF7A1A);
  static const green = Color(0xFF2FBF71);
  static const yellow = Color(0xFFF2B632);
  static const red = Color(0xFFEF4B4B);
  static const blue = Color(0xFF4AA3FF);
  static const ghost = Color(0xFF3A4556);

  static ThemeData theme() {
    const scheme = ColorScheme.dark(
      primary: orange,
      onPrimary: Color(0xFF111111),
      secondary: blue,
      surface: bg,
      onSurface: ink,
      error: red,
    );
    return ThemeData(
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      useMaterial3: true,
      appBarTheme: const AppBarTheme(
        backgroundColor: bg,
        foregroundColor: ink,
        elevation: 0,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: const Color(0xFF121620),
        indicatorColor: orange.withValues(alpha: 0.18),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontSize: 11,
            color: states.contains(WidgetState.selected) ? orange : muted,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected) ? orange : muted,
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: card,
        selectedColor: orange,
        side: const BorderSide(color: line),
        labelStyle: const TextStyle(fontSize: 12, color: ink),
        secondaryLabelStyle: const TextStyle(
          fontSize: 12,
          color: Color(0xFF111111),
          fontWeight: FontWeight.w600,
        ),
        showCheckmark: false,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: orange,
          foregroundColor: const Color(0xFF111111),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ink,
          side: const BorderSide(color: line),
          backgroundColor: card,
          padding: const EdgeInsets.symmetric(vertical: 14),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }
}

/// A rounded panel in the concept art's style.
class HFBox extends StatelessWidget {
  const HFBox({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(10),
    this.borderColor = HF.line,
  });

  final Widget child;
  final EdgeInsets padding;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: HF.card,
        border: Border.all(color: borderColor),
        borderRadius: BorderRadius.circular(12),
      ),
      child: child,
    );
  }
}

/// A small label over a bold value, as in the concept art's stat boxes.
class HFStat extends StatelessWidget {
  const HFStat({
    super.key,
    required this.label,
    required this.value,
    this.valueColor = HF.ink,
    this.note,
  });

  final String label;
  final String value;
  final Color valueColor;
  final String? note;

  @override
  Widget build(BuildContext context) {
    return HFBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: HF.muted, fontSize: 11.5)),
          const SizedBox(height: 3),
          Text(
            value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: valueColor,
              fontWeight: FontWeight.w700,
              fontSize: 15,
            ),
          ),
          if (note != null) ...[
            const SizedBox(height: 2),
            Text(note!, style: const TextStyle(color: HF.muted, fontSize: 11)),
          ],
        ],
      ),
    );
  }
}

class HFSection extends StatelessWidget {
  const HFSection(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: Color(0xFFCFD5DE),
        ),
      ),
    );
  }
}

/// An honest "this needs data we don't have yet" note.
class HFMissingData extends StatelessWidget {
  const HFMissingData(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline, size: 15, color: HF.muted),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: HF.muted, fontSize: 12.5),
            ),
          ),
        ],
      ),
    );
  }
}
