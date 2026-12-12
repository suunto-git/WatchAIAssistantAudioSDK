import Foundation
import nuisdk

public enum STWatchAIRecognitionEvent: Int, Sendable {
    case ready, partial, final, completed, failed
}

public typealias STWatchAIRecognitionHandler = (STWatchAIRecognitionEvent, String?, Int32) -> Void
public typealias STWatchAISynthesisHandler = (Data?, Bool, Int32) -> Void

public final class STWatchAISpeechSDK: NSObject {
    private struct RecognitionHandlers {
        let event: STWatchAIRecognitionHandler
        let audioInputOpen: (@Sendable () -> Void)?
    }

    private let callbacks = Callbacks()
    private var recognizer: NeoNui?
    private var synthesizer: StreamInputTts?

    public func startRecognition(
        configuration: String,
        options: String,
        handler: @escaping STWatchAIRecognitionHandler
    ) -> Int32 {
        startRecognition(configuration: configuration, options: options, onAudioInputOpen: nil, handler: handler)
    }

    /// Starts recognition and reports when NUI opens audio input.
    ///
    /// The audio input callback can arrive on a NUI thread before this method returns.
    /// For manual audio push, call `appendPCM(_:)` on the context that owns this instance
    /// after a successful start and after `onAudioInputOpen` fires.
    public func startRecognition(
        configuration: String,
        options: String,
        onAudioInputOpen: (@Sendable () -> Void)?,
        handler: @escaping STWatchAIRecognitionHandler
    ) -> Int32 {
        guard let recognizer = NeoNui.get_instance() else { return SDK_NOT_INIT }
        callbacks.recognition = RecognitionHandlers(event: handler, audioInputOpen: onAudioInputOpen)
        recognizer.delegate = callbacks
        var code = recognizer.nui_initialize(configuration, logLevel: NUI_LOG_LEVEL_NONE, saveLog: false)
        guard code == SUCCESS else {
            callbacks.recognition = nil
            recognizer.delegate = nil
            return code
        }

        self.recognizer = recognizer
        code = recognizer.nui_set_params(options)
        if code == SUCCESS {
            code = recognizer.nui_dialog_start(MODE_P2T, dialogParam: "{}")
        }
        if code != SUCCESS {
            stopRecognition()
        }
        return code
    }

    public func appendPCM(_ pcm: Data) -> Int32 {
        guard let recognizer else { return SDK_NOT_INIT }
        guard let length = Int32(exactly: pcm.count) else { return ILLEGAL_DATA }
        return pcm.withUnsafeBytes { bytes in
            recognizer.nui_update_audio_data(bytes.bindMemory(to: CChar.self).baseAddress, len: length, firstPack: false)
        }
    }

    /// Ends audio input and keeps recognition callbacks active for the final result.
    public func finishRecognitionInput() -> Int32 {
        guard let recognizer else { return SDK_NOT_INIT }
        return recognizer.nui_dialog_cancel(false)
    }

    public func stopRecognition() {
        callbacks.recognition = nil
        recognizer?.delegate = nil
        recognizer?.nui_dialog_cancel(true)
        recognizer?.nui_release()
        recognizer = nil
    }

    public func startSynthesis(
        ticket: String,
        options: String,
        text: String,
        sessionID: String,
        handler: @escaping STWatchAISynthesisHandler
    ) -> Int32 {
        guard let synthesizer = StreamInputTts.get_instance() else { return SDK_NOT_INIT }
        callbacks.synthesis = handler
        synthesizer.delegate = callbacks
        self.synthesizer = synthesizer
        let code = synthesizer.asyncPlay(
            ticket, parameters: options, text: text, sessionId: sessionID, logLevel: NUI_LOG_LEVEL_NONE, saveLog: false
        )
        if code != SUCCESS {
            stopSynthesis()
        }
        return code
    }

    public func stopSynthesis() {
        callbacks.synthesis = nil
        synthesizer?.delegate = nil
        synthesizer?.cancel()
        synthesizer?.release()
        synthesizer = nil
    }

    private final class Callbacks: NSObject, NeoNuiSdkDelegate, StreamInputTtsDelegate {
        private let lock = NSLock()
        private var recognitionHandlers: RecognitionHandlers?
        private var synthesisHandler: STWatchAISynthesisHandler?

        /// NUI can call its delegates on a different thread from start and stop.
        var recognition: RecognitionHandlers? {
            get { lock.withLock { recognitionHandlers } }
            set { lock.withLock { recognitionHandlers = newValue } }
        }

        var synthesis: STWatchAISynthesisHandler? {
            get { lock.withLock { synthesisHandler } }
            set { lock.withLock { synthesisHandler = newValue } }
        }

        func onNuiAudioStateChanged(_ state: NuiAudioState) {
            if state == STATE_OPEN {
                recognition?.audioInputOpen?()
            }
        }

        func onNuiEventCallback(
            _ event: NuiCallbackEvent,
            dialog _: Int,
            kwsResult _: UnsafePointer<CChar>?,
            asrResult result: UnsafePointer<CChar>?,
            ifFinish _: Bool,
            retCode code: Int32
        ) {
            guard let handler = recognition?.event else { return }
            switch event {
            case EVENT_TRANSCRIBER_STARTED, EVENT_ASR_STARTED:
                handler(.ready, nil, code)
            case EVENT_ASR_PARTIAL_RESULT:
                handler(.partial, result.flatMap { String(validatingUTF8: $0) }, code)
            case EVENT_ASR_RESULT, EVENT_SENTENCE_END:
                handler(.final, result.flatMap { String(validatingUTF8: $0) }, code)
            case EVENT_TRANSCRIBER_COMPLETE:
                handler(.completed, nil, code)
            case EVENT_ASR_ERROR, EVENT_DIALOG_ERROR, EVENT_MIC_ERROR:
                handler(.failed, nil, code)
            default:
                break
            }
        }

        func onStreamInputTtsEventCallback(
            _ event: StreamInputTtsCallbackEvent,
            taskId _: UnsafeMutablePointer<CChar>?,
            sessionId _: UnsafeMutablePointer<CChar>?,
            ret_code code: Int32,
            error_msg _: UnsafeMutablePointer<CChar>?,
            timestamp _: UnsafeMutablePointer<CChar>?,
            all_response _: UnsafeMutablePointer<CChar>?
        ) {
            guard let handler = synthesis else { return }
            switch event {
            case TTS_EVENT_SYNTHESIS_COMPLETE:
                handler(nil, true, SUCCESS)
            case TTS_EVENT_TASK_FAILED:
                handler(nil, false, code == SUCCESS ? DEFAULT_ERROR : code)
            default:
                break
            }
        }

        func onStreamInputTtsDataCallback(_ buffer: UnsafeMutablePointer<CChar>?, len length: Int32) {
            guard let handler = synthesis, let buffer, length > 0 else { return }
            handler(Data(bytes: buffer, count: Int(length)), false, SUCCESS)
        }
    }
}
