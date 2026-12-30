// Copyright (c) 2026 K11n08s. Released under the MIT License.
#import <Preferences/PSListController.h>
#import <objc/runtime.h>
#import <rootless.h>
#import <spawn.h>

@interface SBSRelaunchAction : NSObject
+ (instancetype)actionWithReason:(NSString *)reason options:(NSUInteger)options targetURL:(NSURL *)url;
@end

@interface FBSSystemService : NSObject
+ (instancetype)sharedService;
- (void)sendActions:(NSSet *)actions withResult:(id)result;
@end

@interface SPD17RootListController : PSListController
@end

@implementation SPD17RootListController

- (void)viewDidLoad {
	[super viewDidLoad];
	self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Respring"
		style:UIBarButtonItemStylePlain target:self action:@selector(respring)];
}

- (NSArray *)specifiers {
	if (!_specifiers) _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
	return _specifiers;
}

- (void)respring {
	Class actionClass = objc_getClass("SBSRelaunchAction");
	Class serviceClass = objc_getClass("FBSSystemService");
	if ([actionClass respondsToSelector:@selector(actionWithReason:options:targetURL:)]
		&& [serviceClass respondsToSelector:@selector(sharedService)]
		&& [serviceClass instancesRespondToSelector:@selector(sendActions:withResult:)]) {
		// Option 4 fades to black while SpringBoard restarts.
		id action = [actionClass actionWithReason:@"RestartRenderServer" options:4 targetURL:nil];
		if (action) {
			[[serviceClass sharedService] sendActions:[NSSet setWithObject:action] withResult:nil];
			return;
		}
	}
	pid_t pid;
	char *const arguments[] = {"killall", "-9", "SpringBoard", NULL};
	posix_spawn(&pid, ROOT_PATH("/usr/bin/killall"), NULL, NULL, arguments, NULL);
}

@end
