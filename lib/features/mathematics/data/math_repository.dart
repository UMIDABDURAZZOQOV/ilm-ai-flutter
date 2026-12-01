import 'package:dio/dio.dart';

import '../../../core/network/api_contract.dart';
import '../../../core/widgets/math_figure.dart';

typedef Json = Map<String, dynamic>;

List<Json> _rows(dynamic data) =>
    (data as List).map((v) => Map<String, dynamic>.from(v as Map)).toList();

/// Matematika payload checks for the shared v2 lesson transport.
///
/// The server grades every answer exactly (1/2 = 0,5 = 2/4); the app never
/// receives an expected answer before it submits one. Anything outside this
/// contract is rejected instead of being shown half-rendered.
class MathRepository {
  const MathRepository(this.dio);
  final Dio dio;

  static const answerFormats = {'number', 'expression'};

  Json checked(dynamic data, String shape) {
    if (data is! Map || data['assessment_version'] != 2) {
      throw const ApiCompatibilityException();
    }
    final payload = Map<String, dynamic>.from(data);
    try {
      void text(dynamic v) {
        if (v is! String || v.isEmpty) throw const FormatException();
      }

      void sources(dynamic refs) {
        for (final r in _rows(refs)) {
          text(r['book_id']);
          if (r['pdf_pages'] is! List || r['printed_pages'] is! List) {
            throw const FormatException();
          }
        }
      }

      void figure(dynamic f) {
        if (f == null) return;
        if (f is! Map || !MathFigure.kinds.contains(f['kind'])) {
          throw const FormatException();
        }
      }

      void result(Json r) {
        if (r['passed'] is! bool ||
            r['score'] is! num ||
            r['total'] is! int ||
            r['xp_awarded'] is! int ||
            r['streak_days'] is! int) {
          throw const FormatException();
        }
      }

      if (shape == 'catalog') {
        for (final row in _rows(payload['lessons'])) {
          text(row['key']);
          text(row['title']);
          sources(row['source_refs']);
          if (row['sequence'] is! int ||
              !{'locked', 'available', 'completed'}.contains(row['state'])) {
            throw const FormatException();
          }
        }
      } else if (shape == 'attempt') {
        text(payload['attempt_id']);
        text(payload['title']);
        final content = payload['content'] as Json;
        for (final field in ['cards', 'formulas', 'examples']) {
          for (final item in _rows(content[field])) {
            text(item['title']);
            text(item['body']);
            sources(item['source_refs']);
            figure(item['figure']);
            for (final step in _rows(item['steps'] ?? [])) {
              text(step['body']);
            }
          }
        }
        final questions = _rows(payload['questions']);
        if (questions.isEmpty ||
            questions.length > 50 ||
            payload['answers'] is! Map) {
          throw const FormatException();
        }
        for (final q in questions) {
          text(q['key']);
          text(q['prompt']);
          sources(q['source_refs']);
          figure(q['figure']);
          if (q['response_kind'] == 'concept_selection') {
            final options = _rows(q['options']);
            if (options.length < 2 || options.length > 6) {
              throw const FormatException();
            }
            for (final option in options) {
              text(option['id']);
              text(option['label']);
            }
          } else if (q['response_kind'] == 'math_value') {
            if (!answerFormats.contains(q['answer_format'])) {
              throw const FormatException();
            }
            if (q['answer_format'] == 'expression') {
              final variables = List<String>.from(q['variables'] as List);
              if (variables.isEmpty || variables.any((v) => v.length != 1)) {
                throw const FormatException();
              }
            }
            if (q.containsKey('unit')) text(q['unit']);
          } else {
            throw const FormatException();
          }
        }
        if (payload['result'] != null) result(payload['result'] as Json);
      } else if (shape == 'answer') {
        text(payload['feedback']);
        sources(payload['source_refs']);
        if (payload['is_correct'] is! bool) throw const FormatException();
        if (payload.containsKey('correct_answer')) {
          text(payload['correct_answer']);
        }
        for (final step in _rows(payload['solution'])) {
          text(step['body']);
        }
      } else {
        result(payload);
      }
    } on TypeError {
      throw const InvalidApiResponseException();
    } on FormatException {
      throw const InvalidApiResponseException();
    }
    return payload;
  }
}
