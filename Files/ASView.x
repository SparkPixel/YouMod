#import "Headers.h"

static const void *kASViewKey = &kASViewKey;

%hook _ASDisplayView
- (void)didMoveToWindow {
    %orig;
    if (!self.window) return;
    if (objc_getAssociatedObject(self, kASViewKey)) return;
    NSString *iden = self.accessibilityIdentifier;
    UIViewController *controller = self._viewControllerForAncestor;
    YouModApplyOLEDToDisplayView(self, iden, controller);
    if (iden.length > 0) {
        YouModConfigureDownloadButton(self, iden);
        YouModSetupDownloadGestures(self, iden);
        YouModRemoveShortsPausedButtons(self, iden);
    }
    if (IS_ENABLED(RemoveAds)) YouModFilterAdsDisplayView(self, iden, controller);
    YouModFilterShortsDisplayView(self, iden, controller);
    if (iden.length > 0) objc_setAssociatedObject(self, kASViewKey, @YES, OBJC_ASSOCIATION_ASSIGN);
}
%new
- (void)YouModHandleCommentLongPress:(UILongPressGestureRecognizer *)sender {
    if (sender.state != UIGestureRecognizerStateBegan) return;
    YouModHandleCommentLongPressAction(self);
}
%new
- (void)YouModHandlePostLongPress:(UILongPressGestureRecognizer *)sender {
    if (sender.state != UIGestureRecognizerStateBegan) return;
    YouModHandlePostLongPressAction(self);
}
%new
- (void)YouModDownloadButtonTapped:(UITapGestureRecognizer *)sender {
    if (sender.state != UIGestureRecognizerStateEnded) return;
    YouModHandleDownloadButtonAction(self);
}
%new
- (void)YouModHandleNewDownloadButtonTapped:(UITapGestureRecognizer *)sender {
    if (sender.state != UIGestureRecognizerStateEnded) return;
    YTDefaultSheetController *sheetController = [self._viewControllerForAncestor valueForKey:@"_delegate"];
    _ASDisplayView *moreButton = [sheetController valueForKey:@"_sourceView"];
    [sheetController dismissViewControllerAnimated:YES completion:^{
        YouModHandleDownloadButtonAction(moreButton);
    }];
}
%end

%hook ASCollectionView
- (void)didMoveToWindow {
    %orig;
    if (!self.window) return;
    YouModApplyOLEDCollectionView(self, self.accessibilityIdentifier);
}
%end

static inline BOOL ymDataContainsLiteral(const uint8_t *bytes, size_t len, const char *s, size_t slen) {
    return bytes && len >= slen && memmem(bytes, len, s, slen) != NULL;
}
#define YM_ELM_HAS(b, l, s) ymDataContainsLiteral((b), (l), (s), sizeof(s) - 1)

static UIColor *ymOLEDDynamicBlackWhite(void) {
    static UIColor *color;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        color = [UIColor colorWithDynamicProvider:^UIColor * _Nonnull(UITraitCollection * _Nonnull traitCollection) {
            return traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor blackColor] : [UIColor whiteColor];
        }];
    });
    return color;
}

static UIColor *ymOLEDDynamicBlackClear(void) {
    static UIColor *color;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        color = [UIColor colorWithDynamicProvider:^UIColor * _Nonnull(UITraitCollection * _Nonnull traitCollection) {
            return traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor blackColor] : [UIColor clearColor];
        }];
    });
    return color;
}

%hook YTELMViewController
- (void)viewWillAppear:(BOOL)animated {
    %orig;
    if (objc_getAssociatedObject(self, kASViewKey)) return;
    id renderer = [self valueForKey:@"_renderer"];
    NSData *data = [renderer isKindOfClass:%c(GPBMessage)] ? [(GPBMessage *)renderer data] : nil;
    const uint8_t *bytes = (const uint8_t *)data.bytes;
    size_t len = data.length;
    if (len > 0) {
        if (IS_ENABLED(HideWaterMark) && YM_ELM_HAS(bytes, len, "featured_channel_watermark_overlay.eml")) {
            self.view.hidden = YES;
        } else if (YM_ELM_HAS(bytes, len, "more_drawer.eml")) {
            if (IS_ENABLED(RemoveAds)) YouModRemoveDrawerAds(self);
            if (IS_ENABLED(OLEDTheme)) {
                self.view.backgroundColor = ymOLEDDynamicBlackWhite();
            }
        } else if (IS_ENABLED(OLEDTheme) && (YM_ELM_HAS(bytes, len, "report_form_reason_select_page.eml") || YM_ELM_HAS(bytes, len, "report_form_sign_in_page.eml") || YM_ELM_HAS(bytes, len, "transcript_panel.eml"))) {
            self.view.backgroundColor = ymOLEDDynamicBlackClear();
        } else if (IS_ENABLED(OLEDTheme) && YM_ELM_HAS(bytes, len, "timeline_search_input_form_id") && YM_ELM_HAS(bytes, len, "search_input.eml")) {
            self.view.backgroundColor = ymOLEDDynamicBlackWhite();
        } else if (IS_ENABLED(OLEDTheme) && YM_ELM_HAS(bytes, len, "subscriptions_channel_bar.eml")) {
            UIView *sub = self.view.subviews.firstObject;
            if (sub) {
                sub.backgroundColor = ymOLEDDynamicBlackClear();
            }
        } else if (YM_ELM_HAS(bytes, len, "quick_actions.eml")) {
            YouModRemoveFullscreenActionsButtons(self);
        }
    }
    objc_setAssociatedObject(self, kASViewKey, @YES, OBJC_ASSOCIATION_ASSIGN);
}
%end
