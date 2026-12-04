#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, STWatchAIRecognitionEvent) {
    STWatchAIRecognitionEventReady,
    STWatchAIRecognitionEventPartial,
    STWatchAIRecognitionEventFinal,
    STWatchAIRecognitionEventCompleted,
    STWatchAIRecognitionEventFailed,
};

typedef void (^STWatchAIRecognitionHandler)(STWatchAIRecognitionEvent event, NSString * _Nullable result, int code);
typedef void (^STWatchAISynthesisHandler)(NSData * _Nullable audio, BOOL completed, int code);

@interface STWatchAISpeechSDK : NSObject

- (int)startRecognitionWithConfiguration:(NSString *)configuration
                                 options:(NSString *)options
                                 handler:(STWatchAIRecognitionHandler)handler
    NS_SWIFT_NAME(startRecognition(configuration:options:handler:));
- (int)appendPCM:(NSData *)pcm NS_SWIFT_NAME(appendPCM(_:));
- (void)stopRecognition;

- (int)startSynthesisWithTicket:(NSString *)ticket
                        options:(NSString *)options
                           text:(NSString *)text
                      sessionID:(NSString *)sessionID
                        handler:(STWatchAISynthesisHandler)handler
    NS_SWIFT_NAME(startSynthesis(ticket:options:text:sessionID:handler:));
- (void)stopSynthesis;

@end

@interface STWatchAIOpusDecoder : NSObject

- (instancetype)init NS_UNAVAILABLE;
+ (nullable instancetype)makeDecoder NS_SWIFT_NAME(make());
- (nullable NSData *)decodePacket:(nullable NSData *)packet NS_SWIFT_NAME(decode(_:));

@end

@interface STWatchAIOpusEncoder : NSObject

+ (nullable NSArray<NSData *> *)encodeMonoPCM:(NSData *)pcm NS_SWIFT_NAME(encodeMonoPCM(_:));
+ (NSInteger)frameDurationMS NS_SWIFT_NAME(frameDurationMilliseconds());

@end

NS_ASSUME_NONNULL_END
