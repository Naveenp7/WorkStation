import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'icons.dart';
import 'theme.dart';
import 'utils.dart';

/// App-wide speech-to-text. One text field can listen at a time; the words
/// are appended to whatever is already in that field, live, as you speak.
class Dictation extends ChangeNotifier {
  Dictation._();
  static final Dictation instance = Dictation._();

  final SpeechToText _stt = SpeechToText();
  bool _ready = false;
  bool _available = false;
  TextEditingController? active;
  String _base = '';
  double level = 0;
  String? error;

  bool isActiveFor(TextEditingController c) => active == c && _stt.isListening;

  Future<bool> _init() async {
    if (_ready) return _available;
    _ready = true;
    try {
      _available = await _stt.initialize(
        onStatus: (s) {
          if (s == 'done' || s == 'notListening') _finish();
        },
        onError: (e) {
          error = e.errorMsg;
          _finish();
        },
      );
    } catch (e) {
      _available = false;
      error = e.toString();
    }
    return _available;
  }

  Future<void> toggle(BuildContext context, TextEditingController c) async {
    if (active == c && _stt.isListening) {
      await stop();
      return;
    }
    if (_stt.isListening) await stop();
    final ok = await _init();
    if (!ok) {
      _ready = false; // allow retry after the user grants permission
      if (context.mounted) toast(context, 'Speech recognition isn’t available. Allow microphone access and try again.', error: true);
      return;
    }
    HapticFeedback.mediumImpact();
    active = c;
    final t = c.text;
    _base = t.isEmpty || t.endsWith(' ') || t.endsWith('\n') ? t : '$t ';
    error = null;
    notifyListeners();
    await _stt.listen(
      onResult: (r) {
        if (active != c) return;
        var words = r.recognizedWords;
        if (_base.isEmpty || _base.endsWith('. ') || _base.endsWith('\n')) {
          if (words.isNotEmpty) words = words[0].toUpperCase() + words.substring(1);
        }
        final text = '$_base$words';
        try {
          c.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
        } catch (_) {
          stop(); // field was closed while listening
        }
      },
      onSoundLevelChange: (l) {
        // Android reports roughly -2..10 dB
        level = ((l + 2) / 12).clamp(0.0, 1.0);
        notifyListeners();
      },
      listenOptions: SpeechListenOptions(
        partialResults: true,
        listenMode: ListenMode.dictation,
        cancelOnError: true,
        autoPunctuation: true,
      ),
      pauseFor: const Duration(seconds: 4),
      listenFor: const Duration(minutes: 2),
    );
  }

  Future<void> stop() async {
    try {
      await _stt.stop();
    } catch (_) {}
    _finish();
  }

  void _finish() {
    if (active == null && level == 0) return;
    active = null;
    level = 0;
    notifyListeners();
  }
}

/// Mic button for any text field. Tap to dictate, tap again to stop.
class MicButton extends StatelessWidget {
  final TextEditingController controller;
  final double size;
  final Color? color;
  const MicButton({super.key, required this.controller, this.size = 20, this.color});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Dictation.instance,
      builder: (context, _) {
        final d = Dictation.instance;
        final on = d.isActiveFor(controller);
        return Tooltip(
          message: on ? 'Stop dictation' : 'Dictate',
          child: InkResponse(
            radius: 22,
            onTap: () => d.toggle(context, controller),
            child: SizedBox(
              width: 44,
              height: 44,
              child: Stack(alignment: Alignment.center, children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  width: on ? 30 + 14 * d.level : 0,
                  height: on ? 30 + 14 * d.level : 0,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.danger.withValues(alpha: 0.16)),
                ),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: on ? 30 : 0,
                  height: on ? 30 : 0,
                  decoration: const BoxDecoration(shape: BoxShape.circle, color: AppColors.danger),
                ),
                Icon(on ? Ic.stop : Ic.mic, size: on ? 16 : size, color: on ? Colors.white : (color ?? AppColors.muted)),
              ]),
            ),
          ),
        );
      },
    );
  }
}
