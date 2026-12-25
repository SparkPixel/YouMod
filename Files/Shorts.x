#import "Headers.h"

UIViewController *YouModAppViewController() {
    return UIApplication.sharedApplication.delegate.window.rootViewController;
}

// Enables shorts quality - works best with YTClassicVideoQuality
%hook YTHotConfig
- (BOOL)enableOmitAdvancedMenuInShortsVideoQualityPicker { return IS_ENABLED(EnablesShortsQuality) ? YES : %orig; }
- (BOOL)enableShortsVideoQualityPicker { return IS_ENABLED(EnablesShortsQuality) ? YES : %orig; }
- (BOOL)iosEnableImmersiveLivePlayerVideoQuality { return IS_ENABLED(EnablesShortsQuality) ? YES : %orig; }
- (BOOL)iosEnableShortsPlayerVideoQuality { return IS_ENABLED(EnablesShortsQuality) ? YES : %orig; }
- (BOOL)iosEnableShortsPlayerVideoQualityRestartVideo { return IS_ENABLED(EnablesShortsQuality) ? YES : %orig; }
%end

// Always show Shorts seekbar
%hook YTShortsPlayerViewController
- (BOOL)shouldAlwaysEnablePlayerBar { return IS_ENABLED(ShowShortsSeekbar) ? YES : %orig; }
- (BOOL)shouldEnablePlayerBarOnlyOnPause { return IS_ENABLED(ShowShortsSeekbar) ? NO : %orig; }
%end

%hook YTColdConfig
- (BOOL)iosEnableVideoPlayerScrubber { return IS_ENABLED(ShowShortsSeekbar) ? YES : %orig; }
- (BOOL)mobileShortsTabInlinedExpandWatchOnDismiss { return IS_ENABLED(ShowShortsSeekbar) ? YES : %orig; }
%end

static BOOL isShortsOnlyOn = YES;
static BOOL isFullscreenEnabled = NO;

static const void *kYMShortsButtonsCountKey = &kYMShortsButtonsCountKey;

static BOOL ymAnyShortsOverlayButtonRemoved(void) {
    return IS_ENABLED(RemoveShortsLikeButton)
        || IS_ENABLED(RemoveShortsCommentButton)
        || IS_ENABLED(RemoveShortsShareButton)
        || IS_ENABLED(RemoveShortsRemixButton)
        || IS_ENABLED(RemoveShortsSoundMetadataButton)
        || IS_ENABLED(RemoveShortsSaveButton)
        || IS_ENABLED(RemoveShortsAskButton);
}

static void YouModRemoveShortsOverlayButton(_ASDisplayView *dpView) {
    if (!dpView) return;
    ASDisplayNode *node = dpView.keepalive_node;
    NSArray<ASDisplayNode *> *children = node.yogaChildren;
    NSUInteger count = children.count;
    NSNumber *checked = objc_getAssociatedObject(dpView, kYMShortsButtonsCountKey);
    if (checked && checked.unsignedIntegerValue == count) return;

    const BOOL rmLike = IS_ENABLED(RemoveShortsLikeButton);
    const BOOL rmComment = IS_ENABLED(RemoveShortsCommentButton);
    const BOOL rmShare = IS_ENABLED(RemoveShortsShareButton);
    const BOOL rmRemix = IS_ENABLED(RemoveShortsRemixButton);
    const BOOL rmSound = IS_ENABLED(RemoveShortsSoundMetadataButton);
    const BOOL rmSave = IS_ENABLED(RemoveShortsSaveButton);
    const BOOL rmAsk = IS_ENABLED(RemoveShortsAskButton);

    for (ASDisplayNode *child in [children copy]) {
        NSString *aid = child.accessibilityIdentifier;
        BOOL remove = NO;
        if (aid.length > 0) {
            if (rmLike && ([aid isEqualToString:@"id.reel_like_button"] || [aid isEqualToString:@"id.reel_like_toggled_button"])) remove = YES;
            else if (rmComment && [aid isEqualToString:@"id.reel_comment_button"]) remove = YES;
            else if (rmShare && [aid isEqualToString:@"id.reel_share_button"]) remove = YES;
            else if (rmRemix && [aid isEqualToString:@"id.reel_remix_button"]) remove = YES;
            else if (rmSound && [aid isEqualToString:@"id.reel_pivot_button"]) remove = YES;
            else if (rmAsk && [aid isEqualToString:@"id.reel_ask_button"]) remove = YES;
            else if (rmSave && [aid isEqualToString:@"reel_save_button.eml"]) remove = YES;
        }
        if (!remove && rmSave) {
            ELMNodeController *nc = [child respondsToSelector:@selector(nodeController)] ? [child nodeController] : nil;
            ELMComponent *ow1 = [nc respondsToSelector:@selector(owningComponent)] ? [nc owningComponent] : nil;
            ELMComponent *ow2 = [ow1 respondsToSelector:@selector(owningComponent)] ? [ow1 owningComponent] : nil;
            NSString *uri = YMComponentTemplate(ow2);
            if (uri.length > 0 && [uri containsString:@"reel_save_button.eml"]) remove = YES;
        }
        if (!remove) {
            NSString *desc = child.description;
            if ((rmLike && ([desc containsString:@"id.reel_like_button"] || [desc containsString:@"id.reel_like_toggled_button"]))
                || (rmComment && [desc containsString:@"id.reel_comment_button"])
                || (rmShare && [desc containsString:@"id.reel_share_button"])
                || (rmRemix && [desc containsString:@"id.reel_remix_button"])
                || (rmSound && [desc containsString:@"id.reel_pivot_button"])
                || (rmAsk && [desc containsString:@"id.reel_ask_button"])
                || (rmSave && [desc containsString:@"reel_save_button.eml"])) {
                remove = YES;
            }
        }
        if (remove) [node removeYogaChild:child];
    }
    objc_setAssociatedObject(dpView, kYMShortsButtonsCountKey, @(node.yogaChildren.count), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

%hook YTReelPlayerViewController
- (BOOL)shouldAlwaysEnablePlayerBar { return IS_ENABLED(ShowShortsSeekbar) ? YES : %orig; }
- (BOOL)shouldEnablePlayerBarOnlyOnPause { return IS_ENABLED(ShowShortsSeekbar) ? NO : %orig; }
- (void)loadPlayerBar {
    %orig;
    if ((isShortsOnlyOn && IS_ENABLED(ShortsOnly)) || (isFullscreenEnabled && IS_ENABLED(FullScreenShorts))) [YouModAppViewController() performSelector:@selector(hidePivotBar)];
    YTPlayerViewController *main = self.player;
    if (INTFORVAL(CaptionTrack) != 0) [main performSelector:@selector(YouModAutoCaptions) withObject:nil afterDelay:0.5];
    if (INTFORVAL(ShortsAutoSpeedIndex) != 0) [main performSelector:@selector(YouModSetAutoSpeed) withObject:nil afterDelay:0.5];
}
- (void)handleLoopBehavior {
    NSInteger action = INTFORVAL(ShortsActionIndex);
    if (action == 1) [self reelContentViewRequestsAdvanceToNextVideo:nil];
    else if (action == 2) [self reelContentViewRequestsPlayPauseToggle:nil];
    else %orig;
}
%end

// YT 21.4x: Shorts are hosted by YTReelContainerViewController + YTShortsContentPresenter, not YTReelPlayerViewController
%hook YTReelContainerViewController
- (void)handleLoopBehavior {
    NSInteger action = INTFORVAL(ShortsActionIndex);
    if (action == 1) [[self valueForKey:@"_delegate"] playbackSequentialItemControllerDidRequestNextReel:self isAutoAdvance:YES];
    else if (action == 2) return;
    else %orig;
}
- (void)setupPlayerForPiP { if (!IS_ENABLED(DisablesShortsPiP)) %orig; }
- (void)loadPlayerBarAndShowIfNeeded {
    %orig;
    if ((isShortsOnlyOn && IS_ENABLED(ShortsOnly)) || (isFullscreenEnabled && IS_ENABLED(FullScreenShorts))) [YouModAppViewController() performSelector:@selector(hidePivotBar)];
    YTPlayerViewController *main = self.player;
    if (INTFORVAL(CaptionTrack) != 0) [main performSelector:@selector(YouModAutoCaptions) withObject:nil afterDelay:0.5];
    if (INTFORVAL(ShortsAutoSpeedIndex) != 0) [main performSelector:@selector(YouModSetAutoSpeed) withObject:nil afterDelay:0.5];
}
%end

%hook YTReelPlayerBarIntegrationController
- (void)updatePlayerBarVisibility:(BOOL)visible { %orig(IS_ENABLED(ShowShortsSeekbar) ? YES : visible); }
%end

%hook YTReelTopBarView
- (void)didMoveToWindow {
    %orig;
    if (IS_ENABLED(HideShortsTopbar)) self.hidden = YES;
}
- (void)setHidden:(BOOL)arg { %orig(IS_ENABLED(HideShortsTopbar) ? YES : arg); }
- (void)setAlpha:(CGFloat)arg { %orig(IS_ENABLED(HideShortsTopbar) ? 0.0 : arg); }
%end

%hook YTReelAccessoryView
- (void)setAccessoryViewElementRenderer:(YTIElementRenderer *)renderer hdrUIBoostRatio:(float)ratio {
    if (IS_ENABLED(HideShortsSubbar) && renderer) {
        NSData *data = [renderer data];
        if (data.length >= 23 && memmem(data.bytes, data.length, "shorts_paused_state.eml", 23) != NULL) return;
    }
    %orig;
}
%end

void YouModRemoveShortsPausedButtons(_ASDisplayView *self, NSString *iden) {
    if (!IS_ENABLED(RemoveShortsPausedSubButton) && !IS_ENABLED(RemoveShortsPausedLiveButton) && !IS_ENABLED(RemoveShortsPausedLensButton) && !IS_ENABLED(RemoveShortsPausedTrendsButton)) return;
    if (![iden containsString:@"id.ui.shorts_paused_state."] && ![iden hasSuffix:@"_button"]) return;
    ASScrollView *view = (ASScrollView *)self.superview;
    if (![view isKindOfClass:%c(ASScrollView)]) return;
    NSDictionary *buttonsList = @{
        @"id.ui.shorts_paused_state.subscriptions_button": @(IS_ENABLED(RemoveShortsPausedSubButton)),
        @"id.ui.shorts_paused_state.live_button": @(IS_ENABLED(RemoveShortsPausedLiveButton)),
        @"id.ui.shorts_paused_state.lens_button": @(IS_ENABLED(RemoveShortsPausedLensButton)),
        @"id.ui.shorts_paused_state.trends_button" : @(IS_ENABLED(RemoveShortsPausedTrendsButton))
    };
    for (NSString *button in buttonsList) {
        if ([buttonsList[button] boolValue] && [iden isEqualToString:button]) {
            ASDisplayNode *node = view.scrollNode;
            for (ASDisplayNode *child in node.yogaChildren) {
                if ([child.description containsString:button]) {
                    [node removeYogaChild:child];
                    break;
                }
            }
        }
    }
}

void YouModFilterShortsDisplayView(_ASDisplayView *view, NSString *iden, UIViewController *con) {
    BOOL isShorts = [con isKindOfClass:%c(YTShortsPlayerViewController)] || [con isKindOfClass:%c(YTShortsContentPresenter)];
    if (iden.length > 0 && IS_ENABLED(HideSponsorButton) && ([iden isEqualToString:@"id.sponsor_button"] || [iden isEqualToString:@"eml.reel_sponsor_button"])) {
        if (![con isKindOfClass:%c(YTWatchNextResultsViewController)] && !isShorts) return;
        ASDisplayNode *supNode = ((_ASDisplayView *)view.superview).keepalive_node;
        for (ASDisplayNode *child in supNode.yogaChildren) {
            if ([child.accessibilityIdentifier containsString:@"sponsor_button"] || [child.description containsString:@"sponsor_button"]) {
                [supNode removeYogaChild:child];
                break;
            }
        }
        return;
    }
    if (!isShorts) return;
    if (iden.length > 0) {
        if (([iden isEqualToString:@"product_sticker.main_target"] || [iden isEqualToString:@"product_sticker.secondary_target"]) && IS_ENABLED(HideShortsProducts)) { view.hidden = YES; return; }
        if ([iden isEqualToString:@"id.elements.components.suggested_action"] && IS_ENABLED(HideShortsRecbar)) { view.hidden = YES; return; }
        if ([iden isEqualToString:@"eml.shorts-disclosures"] && IS_ENABLED(RemoveShortsDisclosure)) {
            _ASDisplayView *dpView = (_ASDisplayView *)((_ASDisplayView *)view.superview).superview;
            ASDisplayNode *node = dpView.keepalive_node;
            _ASDisplayView *maindpView = (_ASDisplayView *)dpView.superview;
            ASDisplayNode *mainNode = maindpView.keepalive_node;
            [mainNode removeYogaChild:node];
            return;
        }
        if (IS_ENABLED(RemoveShortsSubButton) && [iden hasSuffix:@"_subscribe_button"] && [iden hasPrefix:@"eml."]) {
            if ([iden isEqualToString:@"eml.animated_subscribe_button"] || [iden isEqualToString:@"eml.compact_subscribe_button"]) {
                view.hidden = YES;
            } else if ([iden isEqualToString:@"eml.compact_avatar_subscribe_button"]) {
                ASDisplayNode *node = ((_ASDisplayView *)view).keepalive_node;
                [node removeYogaChild:node.yogaChildren.lastObject];
                [view setValue:nil forKey:@"_gestureRecognizers"];
            }
            return;
        }
        if ([iden isEqualToString:@"eml.shorts-video-title-new"] && IS_ENABLED(RemoveShortsVideoTitle)) {
            _ASDisplayView *title = view;
            for (int i=0; i<3; i++) title = (_ASDisplayView *)title.superview;
            ASDisplayNode *node = title.keepalive_node;
            title = (_ASDisplayView *)title.superview;
            [title.keepalive_node removeYogaChild:node];
            return;
        }
        if ([iden isEqualToString:@"eml.reel_channel_bar.channel_name"] && IS_ENABLED(RemoveShortsChannelName)) {
            _ASDisplayView *bruh = view;
            for (int i=0; i<=1; i++) bruh = (_ASDisplayView *)bruh.superview;
            ASDisplayNode *node = bruh.keepalive_node;
            [node removeYogaChild:node.yogaChildren.lastObject];
            return;
        }
        if ([iden isEqualToString:@"decorated-avatar-id"] && IS_ENABLED(RemoveShortsChannelProfile)) {
            ASDisplayNode *node = ((_ASDisplayView *)view.superview).keepalive_node;
            [node removeYogaChild:node.yogaChildren.firstObject];
            return;
        }
    }
    const BOOL rmCommentBar = IS_ENABLED(RemoveShortsCommentBar);
    const BOOL hideSurveys = IS_ENABLED(HideSurveys);
    const BOOL rmRelated = IS_ENABLED(RemoveShortsRelatedButtons);
    if (!rmCommentBar && !hideSurveys && !rmRelated) return;

    ASDisplayNode *no = view.keepalive_node;
    ELMNodeController *nc = [no respondsToSelector:@selector(nodeController)] ? [no nodeController] : nil;
    if (!nc) return;
    if ((rmCommentBar || hideSurveys) && [nc respondsToSelector:@selector(owningComponent)]) {
        ELMComponent *ow = [nc owningComponent];
        NSString *uri = [ow respondsToSelector:@selector(templateURI)] ? [ow templateURI] : nil;
        if (uri.length > 0 && ((rmCommentBar && [uri containsString:@"participation_bar.eml"]) || (hideSurveys && [uri containsString:@"in_short_survey.eml"]))) {
            ASDisplayNode *supNode = ((_ASDisplayView *)view.superview).keepalive_node;
            [supNode removeYogaChild:no];
            return;
        }
    }
    if (rmRelated && [nc respondsToSelector:@selector(children)]) {
        NSArray *children = [nc children];
        id first = [children isKindOfClass:[NSArray class]] ? children.firstObject : nil;
        if (first) {
            ELMComponent *ow = [first respondsToSelector:@selector(owningComponent)] ? [(ELMNodeController *)first owningComponent] : nil;
            NSString *uri = ow ? YMComponentTemplate(ow) : [first description];
            if (uri.length > 0 && [uri containsString:@"reel_carousel.eml"]) {
                ASDisplayNode *supNode = ((_ASDisplayView *)view.superview).keepalive_node;
                [supNode removeYogaChild:no];
            }
        }
    }
}

// bro, it's becoming lowkey tiktok
%hook YTReelWatchRootView
- (void)setBottomActionBarView:(UIView *)view {
    if (IS_ENABLED(RemoveShortsCommentBar)) return;
    %orig;
}
%end

%hook YTAppDelegate
- (void)sceneDidBecomeActive:(UIScene *)scene {
    %orig;
    if ((isFullscreenEnabled && IS_ENABLED(FullScreenShorts)) || (isShortsOnlyOn && IS_ENABLED(ShortsOnly))) [YouModAppViewController() performSelector:@selector(hidePivotBar)];
}
%end

// Filtering Shorts overlay buttons
%hook YTReelWatchPlaybackOverlayView
- (void)layoutActionBar {
    %orig;
    if (!ymAnyShortsOverlayButtonRemoved()) return;
    _ASDisplayView *view = nil;
    @try {
        view = [self valueForKey:@"_playerOverlayView"];
    } @catch (id ex) {}
    if (view != nil) {
        _ASDisplayView *check = view;
        while (view.subviews.count == 1) view = view.subviews[0];
        if (view.subviews.count > 1 && view != check && [view isKindOfClass:%c(_ASDisplayView)]) YouModRemoveShortsOverlayButton(view.subviews[1]);
    } else {
        view = [self valueForKey:@"_actionBarComponentView"];
        if (view == nil) return;
        _ASDisplayView *check = view;
        while (view.subviews.count == 1) view = view.subviews[0];
        if (view != check && view.subviews.count > 1 && [view isKindOfClass:%c(_ASDisplayView)]) YouModRemoveShortsOverlayButton(view);
    }
}
- (void)setLensButtonElementRenderer:(YTIElementRenderer *)renderer { if (!IS_ENABLED(RemoveShortsCenterLensButton)) %orig; }
%end

// new hook for newer YT
%hook YTShortsContentPresenterView
- (void)layoutSubviews {
    %orig;
    if (!ymAnyShortsOverlayButtonRemoved()) return;
    _ASDisplayView *view = [self valueForKey:@"_overlayView"];
    _ASDisplayView *check = view;
    while (view.subviews.count == 1) view = view.subviews[0];
    if (view.subviews.count > 1 && view != check && [view isKindOfClass:%c(_ASDisplayView)]) YouModRemoveShortsOverlayButton(view.subviews[1]);
}
- (void)setLensButtonElementRenderer:(YTIElementRenderer *)renderer { if (!IS_ENABLED(RemoveShortsCenterLensButton)) %orig; }
%end

%hook YTPlayerView
- (void)didPinch:(UIPinchGestureRecognizer *)gesture {
    %orig;
    BOOL isNotOk = isShortsOnlyOn && IS_ENABLED(ShortsOnly);
    if (IS_ENABLED(FullScreenShorts) && !isNotOk) {
        UIViewController *vc = self._viewControllerForAncestor.parentViewController;
        if ([vc isKindOfClass:%c(YTShortsPlayerViewController)]
            || [vc isKindOfClass:%c(YTReelContainerViewController)]) {
            UIView *mainView = vc.view;
            @try {
                mainView = [mainView valueForKey:@"_overlayView"];
            } @catch (id ex) {
                mainView = [mainView valueForKey:@"_playbackOverlay"];
            }
            UIViewController *appVC = YouModAppViewController();
            if (gesture.scale > 1) {
                isFullscreenEnabled = YES;
                [appVC performSelector:@selector(hidePivotBar)];
                [UIView animateWithDuration:0.3 animations:^{ mainView.alpha = 0; }];
            } else {
                isFullscreenEnabled = NO;
                [appVC performSelector:@selector(showPivotBar)];
                [UIView animateWithDuration:0.3 animations:^{ mainView.alpha = 1; }];
            }
        }
    }
}
%new
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)otherGestureRecognizer {
    if (gestureRecognizer == [self valueForKey:@"_pinchRecognizer"]) return NO;
    return YES;
}
%new
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)otherGestureRecognizer {
    if (gestureRecognizer == [self valueForKey:@"_pinchRecognizer"]) return YES;
    return NO;
}
%end

%hook YTReelFreeZoomOverlayView
- (void)didMoveToWindow {
    %orig;
    if (IS_ENABLED(FullScreenShorts)) [self removeFromSuperview];
}
%end

%hook YTReelContentView
%property (nonatomic, retain) UILongPressGestureRecognizer *YouModExitShortsOnlyGesture;
- (void)setUpGestureRecognizers {
    %orig;
    self.playbackOverlay.alpha = !isFullscreenEnabled;
    if (IS_ENABLED(ShortsOnly) && isShortsOnlyOn && !self.YouModExitShortsOnlyGesture) {
        self.YouModExitShortsOnlyGesture = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(YouModTurnOffShortsOnly:)];
        self.YouModExitShortsOnlyGesture.numberOfTouchesRequired = 2;
        self.YouModExitShortsOnlyGesture.minimumPressDuration = 0.5;
        [self addGestureRecognizer:self.YouModExitShortsOnlyGesture];
    }
}
%new
- (void)YouModTurnOffShortsOnly:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateBegan) return;
    isShortsOnlyOn = NO;
    [self removeGestureRecognizer:self.YouModExitShortsOnlyGesture];
    self.YouModExitShortsOnlyGesture = nil;
    UIView *parent = sbGetNotificationParent();
    [YouModPillView showSuccessInView:parent message:LOC(@"SHORTS_ONLY_DISABLED") duration:3.0];
    [YouModAppViewController() performSelector:@selector(showPivotBar)];
    [UIView animateWithDuration:0.3 animations:^{ self.playbackOverlay.alpha = 1; }];
}
%end

%hook YTReelContainerView
%property (nonatomic, retain) UILongPressGestureRecognizer *YouModExitShortsOnlyGesture;
- (void)setOverlayView:(UIView *)overlayView {
    %orig;
    if (overlayView) overlayView.alpha = !isFullscreenEnabled;
    if (IS_ENABLED(ShortsOnly) && isShortsOnlyOn && !self.YouModExitShortsOnlyGesture) {
        self.YouModExitShortsOnlyGesture = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(YouModTurnOffShortsOnly:)];
        self.YouModExitShortsOnlyGesture.numberOfTouchesRequired = 2;
        self.YouModExitShortsOnlyGesture.minimumPressDuration = 0.5;
        [self addGestureRecognizer:self.YouModExitShortsOnlyGesture];
    }
}
%new
- (void)YouModTurnOffShortsOnly:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateBegan) return;
    isShortsOnlyOn = NO;
    [self removeGestureRecognizer:self.YouModExitShortsOnlyGesture];
    self.YouModExitShortsOnlyGesture = nil;
    UIView *parent = sbGetNotificationParent();
    [YouModPillView showSuccessInView:parent message:LOC(@"SHORTS_ONLY_DISABLED") duration:3.0];
    [YouModAppViewController() performSelector:@selector(showPivotBar)];
    [UIView animateWithDuration:0.3 animations:^{ self.overlayView.alpha = 1; }];
}
%end

%hook YTAppViewControllerImpl
- (void)showPivotBar { if (!(isShortsOnlyOn && IS_ENABLED(ShortsOnly))) %orig; }
%end