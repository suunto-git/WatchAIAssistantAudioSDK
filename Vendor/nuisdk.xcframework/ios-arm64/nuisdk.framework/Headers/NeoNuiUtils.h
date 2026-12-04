#ifndef NeoNuiUtils_h
#define NeoNuiUtils_h

#ifdef DEBUG_MODE
#define TLog( s, ... ) NSLog( s, ##__VA_ARGS__ )
#else
#define TLog( s, ... )
#endif

#import <Foundation/Foundation.h>
// iOS / macOS 共用头文件, 按平台引入对应 UI 框架。
#if TARGET_OS_OSX
#import <AppKit/AppKit.h>
#else
#import <UIKit/UIKit.h>
#endif

NS_ASSUME_NONNULL_BEGIN

@interface NeoNuiUtils : NSObject

@property (readonly) void* nui_utils;

+ (instancetype)get_instance;

- (const char *)nui_utils_refresh_apikey:(const char *)apikey
                                     Url:(const char *)url;

/// 获取 SDK 完整版本号，无需先初始化 SDK。
- (const char *)nui_utils_get_version;

/// 获取 SDK 编译时绑定的产品 AppCode，无需先初始化 SDK。
- (const char *)nui_utils_get_app_code;

/// 拼写有误（uitls），请使用 nui_utils_get_version，两者行为一致。
- (const char *)nui_uitls_get_version
    __deprecated_msg("Misspelled, use nui_utils_get_version instead.");

/// 拼写有误（uitls），请使用 nui_utils_get_app_code，两者行为一致。
- (const char *)nui_uitls_get_app_code
    __deprecated_msg("Misspelled, use nui_utils_get_app_code instead.");

+ (NSString *)replenishHardwareInfo:(NSString *)params;

+ (NSDictionary *)hardwareInfo;

+ (NSString*)getDeviceType;

+ (NSString *)getDeviceModel;

+ (NSString*)getDeviceName;

@end

NS_ASSUME_NONNULL_END

#endif /* NeoNuiUtils_h */

