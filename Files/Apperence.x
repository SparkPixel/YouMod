#import "Headers.h"

UIColor *YMOLEDDynamicColor(UIView *view, UIColor *lightColor) {
    (void)view;
    if (!lightColor || lightColor == [UIColor clearColor]) {
        static UIColor *blackOrClear = nil;
        static dispatch_once_t onceToken;
        dispatch_once(&onceToken, ^{
            blackOrClear = [UIColor colorWithDynamicProvider:^UIColor * _Nonnull(UITraitCollection * _Nonnull traitCollection) {
                return traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor blackColor] : [UIColor clearColor];
            }];
        });
        return blackOrClear;
    }
    if (lightColor == [UIColor whiteColor]) {
        static UIColor *blackOrWhite = nil;
        static dispatch_once_t onceToken;
        dispatch_once(&onceToken, ^{
            blackOrWhite = [UIColor colorWithDynamicProvider:^UIColor * _Nonnull(UITraitCollection * _Nonnull traitCollection) {
                return traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor blackColor] : [UIColor whiteColor];
            }];
        });
        return blackOrWhite;
    }
    return [UIColor colorWithDynamicProvider:^UIColor * _Nonnull(UITraitCollection * _Nonnull traitCollection) {
        return traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor blackColor] : lightColor;
    }];
}

// Subtle channel-harmonized cyan-teal link accent (WCAG AA 5.03:1 Light / AAA 11.94:1 Dark OLED)
static UIColor *YMChannelLinkAccentColor(BOOL darkMode) {
    static UIColor *lightLink = nil;
    static UIColor *darkLink = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        lightLink = [UIColor colorWithRed:10.0 / 255.0 green:120.0 / 255.0 blue:155.0 / 255.0 alpha:1.0];
        darkLink = [UIColor colorWithRed:82.0 / 255.0 green:212.0 / 255.0 blue:232.0 / 255.0 alpha:1.0];
    });
    return darkMode ? darkLink : lightLink;
}

%hook YTCommonColorPalette
- (UIColor *)baseBackground { return (self.pageStyle == 1 && IS_ENABLED(OLEDTheme)) ? [UIColor blackColor] : %orig; }
- (UIColor *)brandBackgroundSolid { return (self.pageStyle == 1 && IS_ENABLED(OLEDTheme)) ? [UIColor blackColor] : %orig; }
- (UIColor *)brandBackgroundPrimary { return (self.pageStyle == 1 && IS_ENABLED(OLEDTheme)) ? [UIColor blackColor] : %orig; }
- (UIColor *)brandBackgroundSecondary { return (self.pageStyle == 1 && IS_ENABLED(OLEDTheme)) ? [UIColor blackColor] : %orig; }
- (UIColor *)raisedBackground { return (self.pageStyle == 1 && IS_ENABLED(OLEDTheme)) ? [UIColor blackColor] : %orig; }
- (UIColor *)staticBrandBlack { return (self.pageStyle == 1 && IS_ENABLED(OLEDTheme)) ? [UIColor blackColor] : %orig; }
- (UIColor *)generalBackgroundA { return (self.pageStyle == 1 && IS_ENABLED(OLEDTheme)) ? [UIColor blackColor] : %orig; }
- (UIColor *)brandLinkText { return YMChannelLinkAccentColor(self.pageStyle == 1); }
- (UIColor *)themedBlue { return YMChannelLinkAccentColor(self.pageStyle == 1); }
%end

%group OLEDTheme
%hook YTColor
+ (UIColor *)black0 { return [UIColor blackColor]; }
+ (UIColor *)black1 { return [UIColor blackColor]; }
+ (UIColor *)black2 { return [UIColor blackColor]; }
+ (UIColor *)black3 { return [UIColor blackColor]; }
+ (UIColor *)black4 { return [UIColor blackColor]; }
%end

%hook YTInnerTubeCollectionViewController
- (UIColor *)backgroundColor:(NSInteger)pageStyle { return pageStyle == 1 ? [UIColor blackColor] : %orig; }
%end

void YouModApplyOLEDToDisplayView(_ASDisplayView *view, NSString *iden, UIViewController *controller) {
    BOOL glass = YouModLiquidGlassActive();
    BOOL oled = IS_ENABLED(OLEDTheme);
    if (!glass && !oled) return;
    if ([controller isKindOfClass:%c(YTActionSheetDialogViewController)] || [controller isKindOfClass:%c(YTBottomSheetController)]) {
        if ([view.superview.accessibilityIdentifier isEqualToString:@"eml.animated_subscribe_button"]) return;
        if (glass) {
            // Liquid glass: the action sheet's panels are transparent, so its content
            // has to be too — otherwise the cells read as opaque cards on the glass.
            view.backgroundColor = [UIColor clearColor];
            return;
        }
        if (oled) {
            view.backgroundColor = YMOLEDDynamicColor(view, [UIColor clearColor]);
        }
        return;
    }
    if (!oled) return;
    if ([controller isKindOfClass:%c(YTRelatedVideosCollectionViewController)]) return;
    if (iden.length > 0) {
        static NSSet *blackViews = nil;
        static dispatch_once_t onceToken;
        dispatch_once(&onceToken, ^{
            blackViews = [NSSet setWithObjects:
                @"id.elements.components.comment_composer",
                @"id.subs.subscriptions_channel_bar",
                @"eml.cvr",
                @"eml.vwc",
                @"intro_dialog",
                @"PAmedia_hub_device_picker.engagement_panel_header", nil
            ];
        });
        if ([blackViews containsObject:iden]) {
            view.backgroundColor = YMOLEDDynamicColor(view, [UIColor clearColor]);
            return;
        }
        if ([iden isEqualToString:@"id.elements.components.filter_chip_bar"]) {
            UIColor *dynamicColor = YMOLEDDynamicColor(view, [UIColor clearColor]);
            view.backgroundColor = dynamicColor;
            view.superview.backgroundColor = dynamicColor;
            return;
        }
        if ([iden isEqualToString:@"eml.live_chat_text_message"] && [controller isKindOfClass:%c(YCHAsyncLiveChatCollectionViewController)]) {
            YCHAsyncLiveChatCollectionViewController *con = (YCHAsyncLiveChatCollectionViewController *)controller;
            if ([con.view isKindOfClass:%c(YCHAsyncLiveChatImmersiveCollectionView)]) return;
            view.backgroundColor = YMOLEDDynamicColor(view, [UIColor whiteColor]);
            return;
        }
    }
    // Check component template URI directly via respondsToSelector: (no @try/@catch exception storms
    // and no heavy [owningComponent description] serialization on every scrolling feed node).
    ELMNodeController *nodeCon = view.keepalive_node.nodeController;
    if (!nodeCon || ![nodeCon respondsToSelector:@selector(parent)]) return;
    id parent1 = [nodeCon parent];
    if (!parent1) return;
    if ([parent1 respondsToSelector:@selector(owningComponent)]) {
        ELMComponent *comp1 = [(ELMNodeController *)parent1 owningComponent];
        NSString *uri1 = [comp1 respondsToSelector:@selector(templateURI)] ? [comp1 templateURI] : nil;
        if (uri1.length > 0 && ([uri1 containsString:@"live_chat_buy_flow_panel_header.eml"]
            || [uri1 containsString:@"missing_content_view.eml"])) {
            view.backgroundColor = YMOLEDDynamicColor(view, [UIColor clearColor]);
            return;
        }
    }
    if ([parent1 respondsToSelector:@selector(parent)]) {
        id parent2 = [(ELMNodeController *)parent1 parent];
        if (parent2 && [parent2 respondsToSelector:@selector(owningComponent)]) {
            ELMComponent *comp2 = [(ELMNodeController *)parent2 owningComponent];
            NSString *uri2 = [comp2 respondsToSelector:@selector(templateURI)] ? [comp2 templateURI] : nil;
            if (uri2.length > 0 && [uri2 containsString:@"macro_markers_list_item.eml"]) {
                view.backgroundColor = YMOLEDDynamicColor(view, [UIColor clearColor]);
            }
        }
    }
}

void YouModApplyOLEDCollectionView(ASCollectionView *view, NSString *iden) {
    if (!IS_ENABLED(OLEDTheme) || ![iden isEqualToString:@"eml.chip_bar_collection"]) return;
    view.backgroundColor = YMOLEDDynamicColor(view, [UIColor clearColor]);
}

%hook GOODialogContentView
- (void)didMoveToWindow {
    %orig;
    for (UIView *sub in self.subviews) {
        if ([sub isKindOfClass:%c(YTELMView)]) {
            UIView *view = sub.subviews.firstObject;
            if (view) view.backgroundColor = YouModLiquidGlassActive() ? [UIColor clearColor] : YMOLEDDynamicColor(view, [UIColor whiteColor]);
            break;
        }
    }
}
%end

%hook MDCInkView
- (void)didMoveToWindow {
    %orig;
    if (![self.superview isKindOfClass:%c(GOODialogActionMDCButton)]) return;
    UIViewController *controller = self._viewControllerForAncestor;
    if ([controller isKindOfClass:%c(YTBottomSheetController)] || [controller isKindOfClass:%c(GOOModalWindowViewController)]) return;
    self.backgroundColor = YouModLiquidGlassActive() ? [UIColor clearColor] : YMOLEDDynamicColor(self, [UIColor clearColor]);
}
%end

%hook YTStartupAnimationViewController
- (void)viewWillAppear:(BOOL)animated {
    UIView *mainView = self.view;
    mainView.backgroundColor = YMOLEDDynamicColor(mainView, [UIColor whiteColor]);
    %orig;
}
%end

%hook YTEngagementPanelView
- (void)setFooterView:(UIView *)view {
    %orig;
    if (!view) return;
    UIView *sub = view.subviews.firstObject;
    sub.backgroundColor = YMOLEDDynamicColor(sub, [UIColor clearColor]);
}
%end
%end

%group OLEDKeyboard
%hook UIKeyboard
- (void)displayLayer:(id)arg1 {
    %orig;
    self.backgroundColor = YMOLEDDynamicColor(self, [UIColor clearColor]);
}
%end

%hook UIPredictionViewController
- (id)_currentTextSuggestions {
    UIKeyboard *keyboard = [%c(UIKeyboard) activeKeyboard];
    UIView *mainView = self.view;
    UIColor *dynamicColor = YMOLEDDynamicColor(mainView, [UIColor clearColor]);
    [mainView setBackgroundColor:dynamicColor];
    keyboard.backgroundColor = dynamicColor;
    return %orig;
}
%end

// Janky OLED keyboard hack
// blame @ZomkaDEV for this
%hook UIKeyboardDockView
- (void)layoutSubviews {
    %orig;
    if (![YMHelpers isDarkMode:self]) return;

    // Pre-iOS 26 and iOS 26+ keyboards are styled differently
    __block CGFloat top = CGFLOAT_MAX, btnH = 0;
    NSMutableArray *vq = [NSMutableArray arrayWithObject:self];
    while (vq.count) {
        UIView *v = vq.firstObject; [vq removeObjectAtIndex:0];
        for (UIView *c in v.subviews) [vq addObject:c];
        if ([v isKindOfClass:NSClassFromString(@"UIKeyboardDockItemButton")]) {
            CGRect r = [v convertRect:v.bounds toView:self];
            top = MIN(top, CGRectGetMinY(r));
            btnH = MAX(btnH, r.size.height);
        }
    }
    if (btnH <= 0 || self.bounds.size.height <= btnH * 2.5) {
        self.backgroundColor = [UIColor blackColor];
        return;
    }

    __weak UIView *weakSelf = self;
    void (^hideBackdrop)(void) = ^{
        UIView *me = weakSelf; if (!me) return;
        CALayer *root = me.window ? me.window.layer : me.layer; if (!root) return;
        Class backdrop = NSClassFromString(@"CABackdropLayer"); if (!backdrop) return;
        NSMutableArray *q = [NSMutableArray arrayWithObject:root];
        while (q.count) {
            CALayer *l = q.firstObject; [q removeObjectAtIndex:0];
            for (CALayer *sub in l.sublayers) [q addObject:sub];
            if ([l isKindOfClass:backdrop]) l.hidden = YES;
        }
    };
    hideBackdrop();
    dispatch_async(dispatch_get_main_queue(), hideBackdrop);

    if (top == CGFLOAT_MAX) return;
    UIView *strip = [self viewWithTag:0x0DEC];
    if (!strip) {
        strip = [[UIView alloc] init];
        strip.tag = 0x0DEC;
        strip.backgroundColor = [UIColor blackColor];
        strip.userInteractionEnabled = NO;
        [self insertSubview:strip atIndex:0];
    }
    strip.frame = CGRectMake(0, top, self.bounds.size.width, self.bounds.size.height - top);
}
%end

// Private class can't be hooked directly; detect it by name via its UIKit base class.
%hook UIInputView
- (void)layoutSubviews {
    %orig;
    if (![self isKindOfClass:NSClassFromString(@"TUIEmojiSearchInputView")] && ![self isKindOfClass:NSClassFromString(@"_SFAutoFillInputView")]) return;
    self.backgroundColor = YMOLEDDynamicColor(self, [UIColor clearColor]);
}
%end

%hook UIKBInputBackdropView
- (void)layoutSubviews {
    %orig;
    self.hidden = [YMHelpers isDarkMode:self];
}
%end

%hook UIKBVisualEffectView
- (void)layoutSubviews {
    %orig;
    if ([YMHelpers isDarkMode:self]) {
        self.backgroundEffects = nil;
        self.backgroundColor = [UIColor blackColor];
        self.hidden = NO;
    } else {
        self.backgroundColor = [UIColor clearColor];
    }
}
%end
%end

%ctor {
    %init;
    if (IS_ENABLED(OLEDTheme)) %init(OLEDTheme);
    if (IS_ENABLED(OLEDKeyboard)) %init(OLEDKeyboard);
}
