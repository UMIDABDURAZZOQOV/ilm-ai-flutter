import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/duo_chrome.dart';

typedef _Json = Map<String, dynamic>;

List<_Json> _rows(dynamic data) =>
    (data as List).map((v) => Map<String, dynamic>.from(v as Map)).toList();

/// Collects a Matematika answer for server grading; it holds no answer key.
///
/// Choice questions show the options (formulas render inside them). Typed
/// questions get one field plus keys for the symbols a phone keyboard hides:
/// the fraction bar, the decimal comma, minus, brackets and the lesson's
/// letters. The server accepts 3/4, 0,75, 0.75 and 2 1/3 alike.
class MathAnswerEditor extends StatefulWidget {
  const MathAnswerEditor({
    super.key,
    required this.question,
    required this.draft,
    required this.enabled,
    required this.onChanged,
    this.feedback,
  });

  final Map<String, dynamic> question, draft;
  final bool enabled;
  final ValueChanged<Map<String, dynamic>> onChanged;

  /// Server verdict for this question once checked; null before checking.
  final Map<String, dynamic>? feedback;

  @override
  State<MathAnswerEditor> createState() => _MathAnswerEditorState();
}

class _MathAnswerEditorState extends State<MathAnswerEditor> {
  late final TextEditingController _value;
  late final FocusNode _focus;
  late _Json _draft;

  @override
  void initState() {
    super.initState();
    _draft = Map.of(widget.draft);
    _value = TextEditingController(text: _draft['value'] as String? ?? '');
    _focus = FocusNode();
  }

  @override
  void dispose() {
    _value.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _change(String field, dynamic value) {
    setState(() => _draft[field] = value);
    widget.onChanged(Map.of(_draft));
  }

  void _insert(String symbol) {
    final selection = _value.selection;
    final start = selection.isValid ? selection.start : _value.text.length;
    final end = selection.isValid ? selection.end : start;
    final text = _value.text.replaceRange(start, end, symbol);
    _value.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: start + symbol.length),
    );
    _change('value', text);
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.question;
    if (q['response_kind'] == 'concept_selection') {
      return Column(
        children: [
          for (final option in _rows(q['options']))
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: DuoChoiceCard(
                text: option['label'] as String,
                selected: _draft['choice_id'] == option['id'],
                answered: widget.feedback != null,
                isCorrectOption:
                    widget.feedback?['correct_answer'] == option['label'] ||
                    (widget.feedback?['is_correct'] == true &&
                        _draft['choice_id'] == option['id']),
                onTap: widget.enabled
                    ? () => _change('choice_id', option['id'])
                    : null,
              ),
            ),
        ],
      );
    }
    final colors = Theme.of(context).extension<AppColors>()!.colors;
    final expression = q['answer_format'] == 'expression';
    final variables = List<String>.from(q['variables'] as List? ?? const []);
    final unit = q['unit'] as String?;
    final keys = [
      if (expression) ...variables,
      '/',
      ',',
      '−',
      if (expression) ...['+', '*', '(', ')', '^'],
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('math-value'),
          controller: _value,
          focusNode: _focus,
          enabled: widget.enabled,
          maxLength: 120,
          autocorrect: false,
          enableSuggestions: false,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
          keyboardType: expression
              ? TextInputType.text
              : const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
          decoration: InputDecoration(
            labelText: expression ? 'Ifoda' : 'Javob',
            hintText: expression
                ? 'Masalan: ${variables.isEmpty ? 'a' : variables.first}*3 + 2'
                : 'Masalan: 12, 3/4, 0,75 yoki 2 1/3',
            suffixText: unit,
            counterText: '',
          ),
          onChanged: (v) => _change('value', v),
        ),
        const SizedBox(height: 10),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final symbol in keys)
              Semantics(
                button: true,
                label: switch (symbol) {
                  '/' => 'kasr chizig‘i',
                  ',' => 'vergul',
                  '−' => 'minus',
                  _ => symbol,
                },
                child: ActionChip(
                  label: Text(
                    symbol,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: colors.text,
                    ),
                  ),
                  onPressed: widget.enabled
                      ? () => _insert(symbol == '−' ? '-' : symbol)
                      : null,
                ),
              ),
          ],
        ),
        if (!expression) ...[
          const SizedBox(height: 8),
          Text(
            'Kasrni / bilan yozing: uchdan ikki — 2/3, aralash son — 2 1/3.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: colors.textSecondary),
          ),
        ],
      ],
    );
  }
}
