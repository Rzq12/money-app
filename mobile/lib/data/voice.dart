// Speaking a transaction into the bill editor, the phone's counterpart of the web's SpeechRecognition:
// one final phrase in the app's language, then it stops by itself.
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// How a listen ended without words: no microphone permission, or anything else.
enum VoiceError { denied, failed }

abstract class Voice {
  /// Listens for one phrase. [onWords] gets the final words; [onError] a failure; [onDone] runs when
  /// listening stops for any reason.
  Future<void> listen({required String lang, required void Function(String words) onWords, required void Function(VoiceError) onError, required void Function() onDone});
  Future<void> stop();

  /// The app's instance; tests swap in a fake.
  static Voice instance = DeviceVoice();
}

class DeviceVoice implements Voice {
  final _stt = SpeechToText();
  void Function(VoiceError)? _onError;
  void Function()? _onDone;

  @override
  Future<void> listen({required String lang, required void Function(String) onWords, required void Function(VoiceError) onError, required void Function() onDone}) async {
    _onError = onError;
    _onDone = onDone;
    final ok = await _stt.initialize(
      onError: (SpeechRecognitionError e) {
        _onError?.call(e.errorMsg.contains('permission') ? VoiceError.denied : VoiceError.failed);
        _onDone?.call();
      },
      onStatus: (s) {
        if (s == SpeechToText.doneStatus || s == SpeechToText.notListeningStatus) _onDone?.call();
      },
    );
    if (!ok) {
      onError(await _stt.hasPermission ? VoiceError.failed : VoiceError.denied);
      onDone();
      return;
    }
    await _stt.listen(
      listenOptions: SpeechListenOptions(partialResults: false, localeId: lang == 'id' ? 'id_ID' : 'en_US'),
      onResult: (r) {
        if (r.finalResult) onWords(r.recognizedWords);
      },
    );
  }

  @override
  Future<void> stop() => _stt.stop();
}
