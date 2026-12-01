import 'package:flutter/material.dart';
import 'package:flutter_math_fork/flutter_math.dart';

/// One piece of text with inline (`$…$`) or display (`$$…$$`) LaTeX.
class MathSegment {
  const MathSegment.text(this.value) : math = false, display = false;
  const MathSegment.math(this.value, {this.display = false}) : math = true;

  final String value;
  final bool math;
  final bool display;
}

/// Splits text into prose and LaTeX. An escaped `\$` stays a dollar sign.
/// An unmatched `$` is kept as plain text, so broken input never hides words.
List<MathSegment> splitMath(String source) {
  final out = <MathSegment>[];
  final prose = StringBuffer();
  var i = 0;
  void flush() {
    if (prose.isNotEmpty) {
      out.add(MathSegment.text(prose.toString()));
      prose.clear();
    }
  }

  while (i < source.length) {
    final char = source[i];
    if (char == r'\' && i + 1 < source.length && source[i + 1] == r'$') {
      prose.write(r'$');
      i += 2;
      continue;
    }
    if (char == r'$') {
      final display = source.startsWith(r'$$', i);
      final open = display ? 2 : 1;
      final close = source.indexOf(display ? r'$$' : r'$', i + open);
      if (close > i + open) {
        flush();
        out.add(
          MathSegment.math(
            source.substring(i + open, close).trim(),
            display: display,
          ),
        );
        i = close + open;
        continue;
      }
    }
    prose.write(char);
    i++;
  }
  flush();
  return out;
}

/// Plain-text approximation of a short LaTeX label, for places that paint
/// text directly (figure labels on a canvas, accessibility, notifications).
String plainMath(String source) {
  var text = source.replaceAll(r'$', '');
  const symbols = {
    r'\times': '×',
    r'\cdot': '·',
    r'\div': '÷',
    r'\le': '≤',
    r'\leq': '≤',
    r'\ge': '≥',
    r'\geq': '≥',
    r'\ne': '≠',
    r'\neq': '≠',
    r'\approx': '≈',
    r'\pi': 'π',
    r'\angle': '∠',
    r'\triangle': '△',
    r'\circ': '°',
    r'\degree': '°',
    r'\pm': '±',
    r'\infty': '∞',
    r'\alpha': 'α',
    r'\beta': 'β',
    r'\gamma': 'γ',
    r'\parallel': '∥',
    r'\perp': '⊥',
    r'\%': '%',
    r'\,': ' ',
  };
  // Longest names first so \leq is not read as \le + q.
  final names = symbols.keys.toList()
    ..sort((a, b) => b.length.compareTo(a.length));
  for (final name in names) {
    text = text.replaceAll(name, symbols[name]!);
  }
  text = text.replaceAllMapped(
    RegExp(r'\\[dt]?frac\{([^{}]*)\}\{([^{}]*)\}'),
    (m) => '${m[1]}/${m[2]}',
  );
  text = text.replaceAllMapped(
    RegExp(r'\\sqrt\{([^{}]*)\}'),
    (m) => '√${m[1]}',
  );
  text = text.replaceAll('^°', '°').replaceAll('^{°}', '°');
  text = text.replaceAllMapped(RegExp(r'\^\{?2\}?'), (_) => '²');
  text = text.replaceAllMapped(RegExp(r'\^\{?3\}?'), (_) => '³');
  text = text.replaceAllMapped(RegExp(r'([∠△]) +'), (m) => m[1]!);
  text = text.replaceAll(RegExp(r'\\(text|mathrm|mathbf)'), '');
  text = text.replaceAll(RegExp(r'[{}]'), '');
  return text
      .replaceAll(RegExp(r'\\'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

/// Text that renders `$…$` LaTeX inline and `$$…$$` as a centred line.
///
/// Used everywhere maths can appear: lesson cards, examples, questions,
/// options, feedback and Ilmo's AI explanations. Text without `$` renders
/// exactly like a plain [Text], so it is safe to use for every subject.
class MathText extends StatelessWidget {
  const MathText(
    this.source, {
    super.key,
    this.style,
    this.textAlign = TextAlign.start,
    this.maxLines,
  });

  final String source;
  final TextStyle? style;
  final TextAlign textAlign;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final base = DefaultTextStyle.of(context).style.merge(style);
    final segments = splitMath(source);
    if (segments.every((s) => !s.math)) {
      return Text(
        source.replaceAll(r'\$', r'$'),
        style: style,
        textAlign: textAlign,
        maxLines: maxLines,
      );
    }
    final blocks = <Widget>[];
    var line = <InlineSpan>[];
    void endLine() {
      if (line.isEmpty) return;
      blocks.add(
        Text.rich(
          TextSpan(children: line),
          style: base,
          textAlign: textAlign,
          maxLines: maxLines,
        ),
      );
      line = <InlineSpan>[];
    }

    for (final segment in segments) {
      if (!segment.math) {
        line.add(TextSpan(text: segment.value));
      } else if (segment.display) {
        endLine();
        blocks.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Center(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: _formula(segment.value, base, MathStyle.display),
              ),
            ),
          ),
        );
      } else {
        // A long inline formula is split at its relations and operators
        // (=, +, −, ×) so it wraps onto the next line instead of overflowing.
        for (final part in _inlineParts(segment.value, base)) {
          line.add(
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              baseline: TextBaseline.alphabetic,
              child: part,
            ),
          );
        }
      }
    }
    endLine();
    if (blocks.length == 1) return blocks.single;
    return Column(
      crossAxisAlignment: textAlign == TextAlign.center
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: blocks,
    );
  }

  /// Plain formulas (as Ilmo AI writes them, without backslashes) read like
  /// the textbook: 3/4 becomes a stacked fraction and * a dot.
  static String plainToTex(String tex) {
    if (tex.contains(r'\')) return tex;
    return tex
        .replaceAllMapped(
          RegExp(r'(?<![\w.,])(\d+)\s*/\s*(\d+)(?![\w.,])'),
          (m) =>
              r'\frac{'
              '${m[1]}'
              '}{'
              '${m[2]}'
              '}',
        )
        .replaceAll('*', r' \cdot ');
  }

  Math _formula(String tex, TextStyle base, MathStyle mathStyle) {
    tex = plainToTex(tex);
    return Math.tex(
      tex,
      mathStyle: mathStyle,
      textStyle: base.copyWith(fontSize: (base.fontSize ?? 16) * 1.08),
      onErrorFallback: (error) => Text(
        plainMath(tex),
        style: base.copyWith(fontWeight: FontWeight.w600),
      ),
    );
  }

  /// The formula as line-breakable pieces; one piece when it cannot split.
  List<Widget> _inlineParts(String tex, TextStyle base) {
    final math = _formula(tex, base, MathStyle.text);
    if (math.parseError != null) return [math];
    try {
      final parts = math.texBreak().parts;
      return parts.isEmpty ? [math] : parts;
    } catch (_) {
      return [math];
    }
  }
}

/// AI and reviewed texts stay selectable; only text with formulas switches to
/// [MathText] (formula widgets cannot be part of a text selection).
Widget mathOrSelectable(String text, {TextStyle? style}) => text.contains(r'$')
    ? MathText(text, style: style)
    : SelectableText(text, style: style);
