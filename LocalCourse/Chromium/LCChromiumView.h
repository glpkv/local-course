#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface LCChromiumView : NSView

- (instancetype)initWithFrame:(NSRect)frame url:(NSURL *)url NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithFrame:(NSRect)frame NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;

- (void)loadURL:(NSURL *)url;
- (void)reloadBrowser;
- (void)closeBrowser;

+ (BOOL)isEngineInstalled;
+ (NSString *)engineVersion;

@end

NS_ASSUME_NONNULL_END
