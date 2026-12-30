// ShyPageDots17
// Copyright (c) 2026 K11n08s. Released under the MIT License.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

#define PREFS_DOMAIN CFSTR("com.k11n08s.shypagedots17")
#define PREFS_CHANGED CFSTR("com.k11n08s.shypagedots17/changed")

static const double kDefaultDelay = 1.0;
static const double kDefaultFade = 0.6;
// How soon to look again when the dots are still in use as the timer fires.
static const double kMinimumRecheck = 0.25;

@interface SBIconListPageControl : UIPageControl
- (BOOL)isScrubbing;
@end

// iOS 16 and later: the pill that holds both the page dots and the Search button.
@interface SBFolderScrollAccessoryView : UIView
@end

@interface SBFolderView : UIView
- (SBIconListPageControl *)pageControl;
- (UIScrollView *)scrollView;
- (BOOL)isEditing;
- (long long)currentPageIndex;
@end

@interface SBRootFolderView : SBFolderView
- (SBFolderScrollAccessoryView *)scrollAccessoryView;
- (id)requirePageDotsVisibilityForReason:(NSString *)reason;
- (id)searchButtonDisabledPageDotsVisibilityAssertion;
- (id)searchButtonUnsupportedHardwarePageDotsVisibilityAssertion;
@end

@protocol SPDInvalidatable
- (void)invalidate;
@end

static BOOL enabled = YES;
static BOOL hideSearch = YES;
static BOOL includeFolders = YES;
static double hideDelay = kDefaultDelay;
static double fadeDuration = kDefaultFade;

static Class rootFolderViewClass;
static Class openFolderViewClass;
static BOOL canFadeAccessory = NO;
static BOOL canFadePageControl = NO;
static NSHashTable *controllers;

#pragma mark - Fader

// Shows or hides one view. SpringBoard also changes the alpha of these views (opening
// folders, Today View, App Library), so its value is kept apart in systemAlpha: it still
// reads back what it set, and the view returns to that value when it is shown again.
@interface SPDFader : NSObject
@property (nonatomic, weak) UIView *view;
@property (nonatomic) CGFloat systemAlpha;
@property (nonatomic) BOOL hidden;
@end

@implementation SPDFader

+ (instancetype)faderForView:(UIView *)view {
	return objc_getAssociatedObject(view, @selector(faderForView:));
}

+ (instancetype)attachToView:(UIView *)view {
	SPDFader *fader = [self new];
	fader.view = view;
	fader.systemAlpha = view.alpha;
	objc_setAssociatedObject(view, @selector(faderForView:), fader, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
	return fader;
}

- (void)detachAnimated:(BOOL)animated {
	[self setHidden:NO animated:animated];
	UIView *view = self.view;
	if (view) objc_setAssociatedObject(view, @selector(faderForView:), nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (void)setHidden:(BOOL)hidden animated:(BOOL)animated {
	if (_hidden == hidden) return;
	_hidden = hidden;
	CALayer *layer = self.view.layer;
	if (!layer) return;

	float from = layer.opacity;
	float to = hidden ? 0.0f : (float)_systemAlpha;
	// Set the final value on the layer. A private setAlpha: cannot cut the fade short this way.
	[UIView performWithoutAnimation:^{ layer.opacity = to; }];
	if (!animated || from == to) return;

	// The animation is only an offset that shrinks to zero. An interrupted fade therefore
	// blends into the next one, and into SpringBoard's own fades, without a jump.
	CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
	fade.additive = YES;
	fade.fromValue = @(from - to);
	fade.toValue = @0;
	fade.duration = fadeDuration;
	fade.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
	fade.preferredFrameRateRange = CAFrameRateRangeMake(60.0f, 120.0f, 120.0f);
	[layer addAnimation:fade forKey:nil]; // no key: fades must be able to overlap
}

@end

#pragma mark - Controller

// Decides when the dots of one folder view are visible. The Home Screen is the root folder.
@interface SPDController : NSObject
@property (nonatomic, weak) SBFolderView *folderView;
@property (nonatomic, strong) SPDFader *fader;
@property (nonatomic, strong) id<SPDInvalidatable> dotsAssertion;
@property (nonatomic) NSUInteger timerGeneration; // bumped to cancel a pending hide
@end

@implementation SPDController

+ (instancetype)controllerForView:(SBFolderView *)view {
	SPDController *controller = objc_getAssociatedObject(view, @selector(controllerForView:));
	if (controller) return controller;
	// Leaves the App Library alone; its categories are folder views too.
	if (![view isKindOfClass:rootFolderViewClass] && !(openFolderViewClass && [view isKindOfClass:openFolderViewClass])) return nil;
	controller = [self new];
	controller.folderView = view;
	objc_setAssociatedObject(view, @selector(controllerForView:), controller, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
	[controllers addObject:controller];
	return controller;
}

- (BOOL)isRoot {
	return [self.folderView isKindOfClass:rootFolderViewClass];
}

- (UIView *)viewToFade {
	SBFolderView *folderView = self.folderView;
	if (!enabled || !folderView || (!self.isRoot && !includeFolders)) return nil;
	if (self.isRoot && canFadeAccessory && [folderView respondsToSelector:@selector(scrollAccessoryView)]) {
		UIView *accessory = [(SBRootFolderView *)folderView scrollAccessoryView];
		if ([accessory isKindOfClass:objc_getClass("SBFolderScrollAccessoryView")]) return accessory;
	}
	UIView *pageControl = folderView.pageControl;
	return canFadePageControl && [pageControl isKindOfClass:objc_getClass("SBIconListPageControl")] ? pageControl : nil;
}

// iOS keeps one of these assertions while the Search button is off, so the dots stay in the pill.
- (BOOL)isSearchButtonInUse {
	SBRootFolderView *root = (SBRootFolderView *)self.folderView;
	if (!self.isRoot || ![root respondsToSelector:@selector(scrollAccessoryView)]) return NO;
	if ([root respondsToSelector:@selector(searchButtonDisabledPageDotsVisibilityAssertion)]
		&& [root searchButtonDisabledPageDotsVisibilityAssertion]) return NO;
	if ([root respondsToSelector:@selector(searchButtonUnsupportedHardwarePageDotsVisibilityAssertion)]
		&& [root searchButtonUnsupportedHardwarePageDotsVisibilityAssertion]) return NO;
	return YES;
}

// In edit mode the dots are the button that opens the page overview, so they must stay.
- (BOOL)mustStayVisible {
	SBFolderView *folderView = self.folderView;
	if ([folderView respondsToSelector:@selector(isEditing)] && folderView.isEditing) return YES;
	return !hideSearch && self.isSearchButtonInUse;
}

// Only a finger counts. The delay starts when it lifts, not when the page has settled.
- (BOOL)isInUse {
	SBFolderView *folderView = self.folderView;
	if ([folderView respondsToSelector:@selector(scrollView)]) {
		UIScrollView *scrollView = folderView.scrollView;
		if (scrollView.isTracking && scrollView.isDragging) return YES;
	}
	SBIconListPageControl *pageControl = folderView.pageControl;
	return [pageControl respondsToSelector:@selector(isScrubbing)] && pageControl.isScrubbing;
}

// While the Search button is hidden, ask iOS to keep the dots in the pill. Otherwise the
// word "Search" would appear for a moment before the pill fades out.
- (void)updateDotsAssertion {
	SBRootFolderView *root = (SBRootFolderView *)self.folderView;
	BOOL wanted = hideSearch && self.fader && self.isRoot;
	if (wanted && !self.dotsAssertion && [root respondsToSelector:@selector(requirePageDotsVisibilityForReason:)]) {
		self.dotsAssertion = [root requirePageDotsVisibilityForReason:@"ShyPageDots17"];
	} else if (!wanted && self.dotsAssertion) {
		id assertion = self.dotsAssertion;
		self.dotsAssertion = nil;
		if ([assertion respondsToSelector:@selector(invalidate)]) [assertion invalidate];
	}
}

// Finds the view to fade. New views start hidden, e.g. after a respring or in a new folder.
- (void)refresh {
	UIView *view = [self viewToFade];
	if (view != self.fader.view || (self.fader && !view)) {
		self.timerGeneration++;
		[self.fader detachAnimated:NO];
		self.fader = view ? [SPDFader attachToView:view] : nil;
		if (view && !self.mustStayVisible) {
			if (self.isInUse) [self scheduleHide];
			else [self.fader setHidden:YES animated:NO];
		}
		// Not during layout, which is where this is usually called from.
		__weak SPDController *weakSelf = self;
		dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf updateDotsAssertion]; });
	} else if (self.fader.hidden && self.mustStayVisible) {
		[self show];
	}
}

- (void)show {
	self.timerGeneration++;
	[self.fader setHidden:NO animated:YES];
}

- (void)scheduleHide {
	[self scheduleHideAfter:hideDelay];
}

- (void)scheduleHideAfter:(double)delay {
	NSUInteger current = ++self.timerGeneration;
	if (!self.fader || self.fader.hidden) return;
	__weak SPDController *weakSelf = self;
	dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
		SPDController *controller = weakSelf;
		if (!controller || current != controller.timerGeneration || controller.mustStayVisible) return;
		if (controller.isInUse) [controller scheduleHideAfter:MAX(hideDelay, kMinimumRecheck)];
		else [controller.fader setHidden:YES animated:YES];
	});
}

- (void)preferencesChanged {
	if (![self viewToFade]) {
		self.timerGeneration++;
		[self.fader detachAnimated:YES];
		self.fader = nil;
	} else {
		if (!self.fader) self.fader = [SPDFader attachToView:[self viewToFade]];
		if (self.mustStayVisible) [self show];
		else [self scheduleHide];
	}
	[self updateDotsAssertion];
}

@end

static void showDots(SBFolderView *view) {
	SPDController *controller = [SPDController controllerForView:view];
	[controller refresh];
	[controller show];
}

static void scheduleHide(SBFolderView *view) {
	[[SPDController controllerForView:view] scheduleHide];
}

#pragma mark - Hooks: when to show

// SBRootFolderView overrides some of these methods. Being called twice does no harm.
%group FolderViews

%hook SBFolderView
- (void)didMoveToWindow {
	%orig;
	if (self.window) [[SPDController controllerForView:self] refresh];
}

- (void)layoutSubviews {
	%orig;
	if (self.window) [[SPDController controllerForView:self] refresh];
}

- (void)scrollViewWillBeginDragging:(id)scrollView {
	%orig;
	showDots(self);
}

- (void)scrollViewDidEndDragging:(id)scrollView willDecelerate:(BOOL)decelerate {
	%orig;
	scheduleHide(self);
}
%end

%hook SBRootFolderView
- (void)scrollViewWillBeginDragging:(id)scrollView {
	%orig;
	showDots(self);
}

- (void)scrollViewDidEndDragging:(id)scrollView willDecelerate:(BOOL)decelerate {
	%orig;
	scheduleHide(self);
}
%end

%end

// Sliding a finger along the dots.
%group Scrubbing

%hook SBFolderView
- (void)pageControlDidBeginScrubbing:(id)pageControl {
	%orig;
	showDots(self);
}

- (void)pageControlDidEndScrubbing:(id)pageControl {
	%orig;
	scheduleHide(self);
}
%end

%hook SBRootFolderView
- (void)pageControlDidBeginScrubbing:(id)pageControl {
	%orig;
	showDots(self);
}

- (void)pageControlDidEndScrubbing:(id)pageControl {
	%orig;
	scheduleHide(self);
}
%end

%end

// Page changes without a touch, e.g. going home twice to return to the first page.
// Changes without animation (returning from an app, unlocking) keep the dots hidden.
%group PageJump
%hook SBFolderView
- (BOOL)setCurrentPageIndex:(long long)index animated:(BOOL)animated completion:(id)completion {
	BOOL moves = animated && self.window && index != self.currentPageIndex;
	if (moves) showDots(self);
	BOOL result = %orig;
	if (moves) scheduleHide(self);
	return result;
}
%end
%end

%group Editing

%hook SBFolderView
- (void)setEditing:(BOOL)editing animated:(BOOL)animated {
	%orig;
	if (editing) showDots(self);
	else scheduleHide(self);
}
%end

%hook SBRootFolderView
- (void)setEditing:(BOOL)editing animated:(BOOL)animated {
	%orig;
	if (editing) showDots(self);
	else scheduleHide(self);
}
%end

%end

#pragma mark - Hooks: the faded views

// Views without a fader are not affected.
%group Accessory
%hook SBFolderScrollAccessoryView
- (void)setAlpha:(CGFloat)alpha {
	SPDFader *fader = [SPDFader faderForView:self];
	if (!fader.hidden) %orig;
	fader.systemAlpha = alpha;
}

- (CGFloat)alpha {
	SPDFader *fader = [SPDFader faderForView:self];
	return fader ? fader.systemAlpha : %orig;
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
	return [SPDFader faderForView:self].hidden ? NO : %orig;
}
%end
%end

%group PageControl
%hook SBIconListPageControl
- (void)setAlpha:(CGFloat)alpha {
	SPDFader *fader = [SPDFader faderForView:self];
	if (!fader.hidden) %orig;
	fader.systemAlpha = alpha;
}

- (CGFloat)alpha {
	SPDFader *fader = [SPDFader faderForView:self];
	return fader ? fader.systemAlpha : %orig;
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
	return [SPDFader faderForView:self].hidden ? NO : %orig;
}
%end
%end

#pragma mark - Preferences

static id preference(CFStringRef key) {
	id value = CFBridgingRelease(CFPreferencesCopyAppValue(key, PREFS_DOMAIN));
	return [value isKindOfClass:[NSNumber class]] ? value : nil;
}

static BOOL boolPreference(CFStringRef key, BOOL fallback) {
	id value = preference(key);
	return value ? [value boolValue] : fallback;
}

static double doublePreference(CFStringRef key, double fallback, double minimum, double maximum) {
	id value = preference(key);
	double number = value ? [value doubleValue] : fallback;
	return number >= minimum && number <= maximum ? number : fallback;
}

static void loadPreferences(void) {
	CFPreferencesAppSynchronize(PREFS_DOMAIN);
	enabled = boolPreference(CFSTR("enabled"), YES);
	hideSearch = boolPreference(CFSTR("hideSearch"), YES);
	includeFolders = boolPreference(CFSTR("folders"), YES);
	hideDelay = doublePreference(CFSTR("hideDelay"), kDefaultDelay, 0.0, 10.0);
	fadeDuration = doublePreference(CFSTR("fadeDuration"), kDefaultFade, 0.1, 2.0);
}

static void preferencesChanged(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef info) {
	dispatch_async(dispatch_get_main_queue(), ^{
		loadPreferences();
		for (SPDController *controller in controllers.allObjects) [controller preferencesChanged];
	});
}

#pragma mark - Setup

static BOOL responds(Class cls, SEL selector) {
	return cls && [cls instancesRespondToSelector:selector];
}

%ctor {
	@autoreleasepool {
		Class folderViewClass = objc_getClass("SBFolderView");
		Class accessoryClass = objc_getClass("SBFolderScrollAccessoryView");
		Class pageControlClass = objc_getClass("SBIconListPageControl");
		rootFolderViewClass = objc_getClass("SBRootFolderView");
		openFolderViewClass = objc_getClass("SBFloatyFolderView");

		// Without these the dots could be hidden but not shown again, so do nothing at all.
		if (!rootFolderViewClass || ![rootFolderViewClass isSubclassOfClass:folderViewClass]
			|| !responds(folderViewClass, @selector(pageControl))
			|| !responds(folderViewClass, @selector(scrollViewWillBeginDragging:))
			|| !responds(folderViewClass, @selector(scrollViewDidEndDragging:willDecelerate:))
			|| (!accessoryClass && !pageControlClass)) {
			NSLog(@"[ShyPageDots17] Unsupported iOS version, not loading");
			return;
		}

		controllers = [NSHashTable weakObjectsHashTable];
		loadPreferences();
		CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, preferencesChanged,
			PREFS_CHANGED, NULL, CFNotificationSuspensionBehaviorDeliverImmediately);

		// Everything below is optional: a missing method only turns off its own feature.
		if (accessoryClass) {
			canFadeAccessory = YES;
			%init(Accessory);
		}
		if (pageControlClass) {
			canFadePageControl = YES;
			%init(PageControl);
		}
		if (responds(folderViewClass, @selector(pageControlDidBeginScrubbing:))
			&& responds(folderViewClass, @selector(pageControlDidEndScrubbing:))) {
			%init(Scrubbing);
		}
		if (responds(folderViewClass, @selector(setCurrentPageIndex:animated:completion:))
			&& responds(folderViewClass, @selector(currentPageIndex))) {
			%init(PageJump);
		}
		if (responds(folderViewClass, @selector(setEditing:animated:))) {
			%init(Editing);
		}
		%init(FolderViews);
	}
}
