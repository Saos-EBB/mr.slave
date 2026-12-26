import 'package:flutter/widgets.dart';

import '../../kernel/plugin/plugin.dart';
import 'correction_page.dart';
import 'glossary.dart';
import 'glossary_page.dart';

/// Lernt aus Verhörern: Was Whisper falsch schreibt, wird vor dem Verstehen
/// ausgebessert.
class GlossaryPlugin extends MiniclawPlugin implements VoiceCorrector {
  GlossaryPlugin(this.glossary);

  final Glossary glossary;

  @override
  String get id => 'glossary';

  @override
  String get name => 'Glossar';

  @override
  VoiceCorrector get corrector => this;

  @override
  Widget buildSettings() => GlossaryPage(glossary: glossary);

  @override
  String correct(String heard) => glossary.correct(heard);

  @override
  Widget buildCorrection(String heard) =>
      CorrectionPage(glossary: glossary, heard: heard);
}
