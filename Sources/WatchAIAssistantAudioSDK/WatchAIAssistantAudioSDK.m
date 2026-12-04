#import "WatchAIAssistantAudioSDK.h"
#import <nuisdk/NeoNui.h>
#import <nuisdk/StreamInputTts.h>
#import <opus.h>

@interface STWatchAISpeechSDK () <NeoNuiSdkDelegate, StreamInputTtsDelegate>
@property (atomic, copy, nullable) STWatchAIRecognitionHandler recognitionHandler;
@property (atomic, copy, nullable) STWatchAISynthesisHandler synthesisHandler;
@property (nonatomic, strong, nullable) NeoNui *recognizer;
@property (nonatomic, strong, nullable) StreamInputTts *synthesizer;
@end

@implementation STWatchAISpeechSDK

- (int)startRecognitionWithConfiguration:(NSString *)configuration
                                 options:(NSString *)options
                                 handler:(STWatchAIRecognitionHandler)handler {
    NeoNui *recognizer = [NeoNui get_instance];
    self.recognitionHandler = handler;
    recognizer.delegate = self;
    int code = [recognizer nui_initialize:configuration.UTF8String logLevel:NUI_LOG_LEVEL_NONE saveLog:NO];
    if (code != SUCCESS) {
        self.recognitionHandler = nil;
        recognizer.delegate = nil;
        return code;
    }
    self.recognizer = recognizer;
    code = [recognizer nui_set_params:options.UTF8String];
    if (code == SUCCESS) {
        code = [recognizer nui_dialog_start:MODE_P2T dialogParam:"{}"];
    }
    if (code != SUCCESS) {
        [self stopRecognition];
    }
    return code;
}

- (int)appendPCM:(NSData *)pcm {
    if (!self.recognizer) {
        return SDK_NOT_INIT;
    }
    return [self.recognizer nui_update_audio_data:pcm.bytes Len:(int)pcm.length FirstPack:NO];
}

- (void)stopRecognition {
    self.recognitionHandler = nil;
    self.recognizer.delegate = nil;
    [self.recognizer nui_dialog_cancel:YES];
    [self.recognizer nui_release];
    self.recognizer = nil;
}

- (void)onNuiEventCallback:(NuiCallbackEvent)event
                   dialog:(long)dialog
                kwsResult:(const char *)wuw
                asrResult:(const char *)result
                 ifFinish:(BOOL)finished
                  retCode:(int)code {
    STWatchAIRecognitionHandler handler = self.recognitionHandler;
    if (!handler) {
        return;
    }
    switch (event) {
        case EVENT_TRANSCRIBER_STARTED:
        case EVENT_ASR_STARTED:
            handler(STWatchAIRecognitionEventReady, nil, code);
            break;
        case EVENT_ASR_PARTIAL_RESULT:
            handler(STWatchAIRecognitionEventPartial, result ? @(result) : nil, code);
            break;
        case EVENT_ASR_RESULT:
        case EVENT_SENTENCE_END:
            handler(STWatchAIRecognitionEventFinal, result ? @(result) : nil, code);
            break;
        case EVENT_TRANSCRIBER_COMPLETE:
            handler(STWatchAIRecognitionEventCompleted, nil, code);
            break;
        case EVENT_ASR_ERROR:
        case EVENT_DIALOG_ERROR:
        case EVENT_MIC_ERROR:
            handler(STWatchAIRecognitionEventFailed, nil, code);
            break;
        default:
            break;
    }
}

- (int)startSynthesisWithTicket:(NSString *)ticket
                        options:(NSString *)options
                           text:(NSString *)text
                      sessionID:(NSString *)sessionID
                        handler:(STWatchAISynthesisHandler)handler {
    self.synthesisHandler = handler;
    StreamInputTts *synthesizer = [StreamInputTts get_instance];
    synthesizer.delegate = self;
    self.synthesizer = synthesizer;
    int code = [synthesizer asyncPlayStreamInputTts:ticket.UTF8String
                                       parameters:options.UTF8String
                                             text:text.UTF8String
                                        sessionId:sessionID.UTF8String
                                         logLevel:NUI_LOG_LEVEL_NONE
                                          saveLog:NO];
    if (code != SUCCESS) {
        [self stopSynthesis];
    }
    return code;
}

- (void)stopSynthesis {
    self.synthesisHandler = nil;
    self.synthesizer.delegate = nil;
    [self.synthesizer cancelStreamInputTts];
    [self.synthesizer releaseStreamInputTts];
    self.synthesizer = nil;
}

- (void)onStreamInputTtsEventCallback:(StreamInputTtsCallbackEvent)event
                              taskId:(char *)taskID
                           sessionId:(char *)sessionID
                            ret_code:(int)returnCode
                           error_msg:(char *)errorMessage
                           timestamp:(char *)timestamp
                        all_response:(char *)response {
    STWatchAISynthesisHandler handler = self.synthesisHandler;
    if (!handler) {
        return;
    }
    if (event == TTS_EVENT_SYNTHESIS_COMPLETE) {
        handler(nil, YES, SUCCESS);
    } else if (event == TTS_EVENT_TASK_FAILED) {
        handler(nil, NO, returnCode == SUCCESS ? DEFAULT_ERROR : returnCode);
    }
}

- (void)onStreamInputTtsDataCallback:(char *)buffer len:(int)length {
    STWatchAISynthesisHandler handler = self.synthesisHandler;
    if (handler && buffer && length > 0) {
        handler([NSData dataWithBytes:buffer length:(NSUInteger)length], NO, SUCCESS);
    }
}

@end

enum {
    WatchAISampleRate = 16000,
    WatchAIChannels = 2,
    WatchAIInputFrameSamples = 960,
    WatchAIOutputFrameDuration = 20,
    WatchAIOutputFrameSamples = WatchAISampleRate * WatchAIOutputFrameDuration / 1000,
    WatchAIMaximumPacketBytes = 1275,
};

@interface STWatchAIOpusDecoder ()
- (nullable instancetype)initWithOpusDecoder;
@end

@implementation STWatchAIOpusDecoder {
    OpusDecoder *_decoder;
}

+ (nullable instancetype)makeDecoder {
    return [[self alloc] initWithOpusDecoder];
}

- (nullable instancetype)initWithOpusDecoder {
    self = [super init];
    if (self) {
        int status = OPUS_OK;
        _decoder = opus_decoder_create(WatchAISampleRate, WatchAIChannels, &status);
        if (status != OPUS_OK || !_decoder) {
            return nil;
        }
    }
    return self;
}

- (void)dealloc {
    if (_decoder) {
        opus_decoder_destroy(_decoder);
    }
}

- (nullable NSData *)decodePacket:(nullable NSData *)packet {
    if (packet && (packet.length == 0 || packet.length > WatchAIMaximumPacketBytes
                   || opus_packet_get_nb_samples(packet.bytes, (opus_int32)packet.length, WatchAISampleRate) != WatchAIInputFrameSamples)) {
        return nil;
    }
    opus_int16 stereo[WatchAIInputFrameSamples * WatchAIChannels];
    int samples = opus_decode(_decoder, packet.bytes, (opus_int32)packet.length, stereo, WatchAIInputFrameSamples, 0);
    if (samples < 0) {
        return nil;
    }
    NSMutableData *mono = [NSMutableData dataWithLength:(NSUInteger)samples * sizeof(opus_int16)];
    opus_int16 *output = mono.mutableBytes;
    for (int index = 0; index < samples; ++index) {
        int left = stereo[index * WatchAIChannels];
        int right = stereo[index * WatchAIChannels + 1];
        output[index] = (opus_int16)((left + right) / WatchAIChannels);
    }
    return mono;
}

@end

@implementation STWatchAIOpusEncoder

+ (NSInteger)frameDurationMS {
    return WatchAIOutputFrameDuration;
}

+ (nullable NSArray<NSData *> *)encodeMonoPCM:(NSData *)pcm {
    if (pcm.length == 0 || pcm.length % sizeof(opus_int16) != 0) {
        return nil;
    }
    int status = OPUS_OK;
    OpusEncoder *encoder = opus_encoder_create(WatchAISampleRate, WatchAIChannels, OPUS_APPLICATION_VOIP, &status);
    if (status != OPUS_OK || !encoder) {
        return nil;
    }
    opus_encoder_ctl(encoder, OPUS_SET_BITRATE(24000));
    opus_encoder_ctl(encoder, OPUS_SET_VBR(0));
    opus_encoder_ctl(encoder, OPUS_SET_FORCE_CHANNELS(WatchAIChannels));

    const uint8_t *input = pcm.bytes;
    NSUInteger samples = pcm.length / sizeof(opus_int16);
    NSMutableArray<NSData *> *packets = [NSMutableArray array];
    for (NSUInteger offset = 0; offset < samples; offset += WatchAIOutputFrameSamples) {
        opus_int16 stereo[WatchAIOutputFrameSamples * WatchAIChannels] = {0};
        NSUInteger frameSamples = MIN(WatchAIOutputFrameSamples, samples - offset);
        for (NSUInteger index = 0; index < frameSamples; ++index) {
            NSUInteger byteIndex = (offset + index) * sizeof(opus_int16);
            uint16_t sample = (uint16_t)input[byteIndex] | ((uint16_t)input[byteIndex + 1] << 8);
            stereo[index * WatchAIChannels] = (opus_int16)sample;
            stereo[index * WatchAIChannels + 1] = (opus_int16)sample;
        }
        unsigned char bytes[WatchAIMaximumPacketBytes];
        int length = opus_encode(encoder, stereo, WatchAIOutputFrameSamples, bytes, sizeof(bytes));
        if (length < 0) {
            opus_encoder_destroy(encoder);
            return nil;
        }
        [packets addObject:[NSData dataWithBytes:bytes length:(NSUInteger)length]];
    }
    opus_encoder_destroy(encoder);
    return packets;
}

@end
