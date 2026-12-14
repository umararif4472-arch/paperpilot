import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../providers/app_provider.dart';
import '../../services/ai_study_service.dart';

/// AI Notes result: read, then save into Notes under the subject.
class AiNotesScreen extends StatelessWidget {
  final String documentName;
  final String notes;
  final String? subjectId;
  const AiNotesScreen({
    super.key,
    required this.documentName,
    required this.notes,
    required this.subjectId,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Notes'),
        actions: [
          TextButton.icon(
            onPressed: () async {
              await context.read<AppProvider>().saveNote(
                title: 'AI Notes — $documentName',
                body: notes,
                subjectId: subjectId,
              );
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Saved to your Notes.')),
              );
            },
            icon: const Icon(Icons.bookmark_add_outlined),
            label: const Text('Save'),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                documentName,
                style: const TextStyle(
                  color: AppTheme.mutedText,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 14),
              SelectableText(
                notes,
                style: const TextStyle(
                  fontSize: 15.5,
                  height: 1.55,
                  color: AppTheme.obsidian,
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Made by AI from your document. Always cross-check '
                'important points with the original.',
                style: TextStyle(color: AppTheme.mutedText, fontSize: 12.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Interactive AI quiz: tap an option, see right/wrong +
/// explanation, final score at the end.
class AiQuizScreen extends StatefulWidget {
  final String documentName;
  final List<AiQuizQuestion> questions;
  const AiQuizScreen({
    super.key,
    required this.documentName,
    required this.questions,
  });

  @override
  State<AiQuizScreen> createState() => _AiQuizScreenState();
}

class _AiQuizScreenState extends State<AiQuizScreen> {
  final Map<int, int> _answers = {};

  int get _score => _answers.entries
      .where((e) => widget.questions[e.key].answerIndex == e.value)
      .length;

  @override
  Widget build(BuildContext context) {
    final answered = _answers.length;
    final total = widget.questions.length;
    return Scaffold(
      appBar: AppBar(title: const Text('AI Quiz')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(22),
          children: [
            Text(
              widget.documentName,
              style: const TextStyle(
                color: AppTheme.mutedText,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              answered == total
                  ? 'Score: $_score / $total'
                  : 'Answered $answered of $total · Score so far: $_score',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppTheme.obsidian,
              ),
            ),
            const SizedBox(height: 16),
            for (var i = 0; i < total; i++) _questionCard(i),
          ],
        ),
      ),
    );
  }

  Widget _questionCard(int i) {
    final q = widget.questions[i];
    final picked = _answers[i];
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.pureWhite,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Q${i + 1}. ${q.question}',
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 15.5,
              color: AppTheme.obsidian,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          for (var o = 0; o < q.options.length; o++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: picked == null
                    ? () => setState(() => _answers[i] = o)
                    : null,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: picked == null
                          ? AppTheme.border
                          : o == q.answerIndex
                          ? AppTheme.teal
                          : o == picked
                          ? Colors.redAccent
                          : AppTheme.border,
                      width:
                          picked != null && (o == q.answerIndex || o == picked)
                          ? 1.6
                          : 1,
                    ),
                    color: picked != null && o == q.answerIndex
                        ? AppTheme.chipBackground
                        : AppTheme.ivory,
                  ),
                  child: Text(
                    '${String.fromCharCode(65 + o)}. ${q.options[o]}',
                    style: const TextStyle(color: AppTheme.obsidian),
                  ),
                ),
              ),
            ),
          if (picked != null && q.explanation.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              picked == q.answerIndex
                  ? 'Correct. ${q.explanation}'
                  : 'Not quite. ${q.explanation}',
              style: const TextStyle(color: AppTheme.mutedText, height: 1.45),
            ),
          ],
        ],
      ),
    );
  }
}

/// AI viva questions: tap to reveal each model answer.
class AiVivaScreen extends StatelessWidget {
  final String documentName;
  final List<AiVivaQuestion> questions;
  const AiVivaScreen({
    super.key,
    required this.documentName,
    required this.questions,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('AI Viva Questions')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(22),
          children: [
            Text(
              documentName,
              style: const TextStyle(
                color: AppTheme.mutedText,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Say your answer out loud first, then tap to check '
              'the model answer.',
              style: TextStyle(color: AppTheme.mutedText, height: 1.45),
            ),
            const SizedBox(height: 16),
            for (var i = 0; i < questions.length; i++)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: AppTheme.pureWhite,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppTheme.border),
                ),
                child: ExpansionTile(
                  shape: const Border(),
                  title: Text(
                    'Q${i + 1}. ${questions[i].question}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppTheme.obsidian,
                      height: 1.4,
                    ),
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          questions[i].answer,
                          style: const TextStyle(
                            height: 1.55,
                            color: AppTheme.obsidian,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
