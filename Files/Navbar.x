#import "Headers.h"

@interface YTHeaderLogoControllerImpl (YouModCustomLogo)
@property (nonatomic, assign) NSInteger pageStyle;
- (UIImage *)defaultLogoImage;
- (void)updateLogoWithImage:(UIImage *)image needsRescaling:(BOOL)needsRescaling withYoodle:(BOOL)withYoodle;
@end

static BOOL YMIsDarkLogoStyle(YTHeaderLogoControllerImpl *ctrl) {
    if ([ctrl respondsToSelector:@selector(pageStyle)]) {
        return ctrl.pageStyle == 1;
    }
    return UITraitCollection.currentTraitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
}

// Bespoke vector-rendered topbar YouTube logo matching the custom app icon:
// coral-pink (#FE5663) -> orchid (#CA54AE) -> electric-violet (#8E4EF8) play badge
// framed by a crisp cyan (#5CE1E6) accent edge + adaptive dark/light wordmark.
static UIImage *YMCustomTopbarLogoImage(BOOL darkMode) {
    static UIImage *lightLogo = nil;
    static UIImage *darkLogo = nil;
    UIImage *cached = darkMode ? darkLogo : lightLogo;
    if (cached) return cached;

    UIFontDescriptor *baseDesc = [UIFont systemFontOfSize:18.5 weight:UIFontWeightBold].fontDescriptor;
    UIFontDescriptor *condensedDesc = [baseDesc fontDescriptorWithSymbolicTraits:(UIFontDescriptorTraitBold | UIFontDescriptorTraitCondensed)];
    UIFont *wordmarkFont = condensedDesc ? [UIFont fontWithDescriptor:condensedDesc size:18.5] : [UIFont systemFontOfSize:18.0 weight:UIFontWeightBold];
    UIColor *wordmarkColor = darkMode
        ? [UIColor whiteColor]
        : [UIColor colorWithRed:15.0 / 255.0 green:15.0 / 255.0 blue:15.0 / 255.0 alpha:1.0];

    NSDictionary *attrs = @{
        NSFontAttributeName: wordmarkFont,
        NSForegroundColorAttributeName: wordmarkColor,
        NSKernAttributeName: @(-0.55)
    };
    NSString *wordmark = @"YouTube";
    CGSize textSize = [wordmark sizeWithAttributes:attrs];

    const CGFloat badgeW = 28.5;
    const CGFloat badgeH = 20.0;
    const CGFloat haloPad = 1.15;
    const CGFloat spacing = 4.5;
    const CGFloat canvasH = 24.0;
    const CGFloat canvasW = ceil(haloPad + badgeW + haloPad + spacing + textSize.width + 1.0);

    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
    format.opaque = NO;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(canvasW, canvasH) format:format];
    UIImage *img = [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextRef cg = ctx.CGContext;
        CGRect haloRect = CGRectMake(0.5, (canvasH - (badgeH + haloPad * 2.0)) / 2.0, badgeW + haloPad * 2.0, badgeH + haloPad * 2.0);
        CGRect badgeRect = CGRectInset(haloRect, haloPad, haloPad);

        // Crisp electric-cyan cutout halo echoing the custom app icon
        UIBezierPath *haloPath = [UIBezierPath bezierPathWithRoundedRect:haloRect cornerRadius:6.2];
        [[UIColor colorWithRed:92.0 / 255.0 green:225.0 / 255.0 blue:230.0 / 255.0 alpha:(darkMode ? 0.92 : 0.96)] setFill];
        [haloPath fill];

        // Coral-pink -> orchid -> electric-violet YouTube play pill
        CGContextSaveGState(cg);
        UIBezierPath *badgePath = [UIBezierPath bezierPathWithRoundedRect:badgeRect cornerRadius:5.2];
        [badgePath addClip];

        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        CGFloat locs[3] = { 0.0, 0.5, 1.0 };
        UIColor *coral = [UIColor colorWithRed:254.0 / 255.0 green:86.0 / 255.0 blue:99.0 / 255.0 alpha:1.0];
        UIColor *orchid = [UIColor colorWithRed:202.0 / 255.0 green:84.0 / 255.0 blue:174.0 / 255.0 alpha:1.0];
        UIColor *violet = [UIColor colorWithRed:142.0 / 255.0 green:78.0 / 255.0 blue:248.0 / 255.0 alpha:1.0];
        NSArray *colors = @[
            (__bridge id)coral.CGColor,
            (__bridge id)orchid.CGColor,
            (__bridge id)violet.CGColor
        ];
        CGGradientRef grad = CGGradientCreateWithColors(space, (__bridge CFArrayRef)colors, locs);
        if (grad) {
            CGContextDrawLinearGradient(
                cg,
                grad,
                CGPointMake(CGRectGetMinX(badgeRect), CGRectGetMinY(badgeRect) + 2.0),
                CGPointMake(CGRectGetMaxX(badgeRect), CGRectGetMaxY(badgeRect) - 2.0),
                kCGGradientDrawsBeforeStartLocation | kCGGradientDrawsAfterEndLocation
            );
            CGGradientRelease(grad);
        }
        CGColorSpaceRelease(space);
        CGContextRestoreGState(cg);

        // Optically centered pure-white play triangle
        CGFloat cx = CGRectGetMidX(badgeRect) + 0.65;
        CGFloat cy = CGRectGetMidY(badgeRect);
        CGFloat tw = 6.8;
        CGFloat th = 7.8;
        UIBezierPath *tri = [UIBezierPath bezierPath];
        [tri moveToPoint:CGPointMake(cx - tw * 0.48, cy - th * 0.5)];
        [tri addLineToPoint:CGPointMake(cx - tw * 0.48, cy + th * 0.5)];
        [tri addLineToPoint:CGPointMake(cx + tw * 0.52, cy)];
        [tri closePath];
        tri.lineJoinStyle = kCGLineJoinRound;
        [[UIColor whiteColor] setFill];
        [tri fill];

        // Crisp adaptive "YouTube" wordmark
        CGFloat textX = CGRectGetMaxX(haloRect) + spacing;
        CGFloat textY = (canvasH - textSize.height) / 2.0 - 0.35;
        [wordmark drawAtPoint:CGPointMake(textX, textY) withAttributes:attrs];
    }];

    img = [img imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
    if (darkMode) darkLogo = img;
    else lightLogo = img;
    return img;
}

// Custom & Premium topbar logo (YouTube 21.x uses YTHeaderLogoControllerImpl)
%hook YTHeaderLogoControllerImpl
- (void)setTopbarLogoRenderer:(YTITopbarLogoRenderer *)renderer {
    NSInteger mode = INTFORVAL(YTLogoIndex);
    if (mode == 1 || mode == 2) {
        YTIIcon *icon = renderer.iconImage;
        if (icon) {
            if (mode == 1) {
                icon.iconType = 537;
                self.premiumLogo = YES;
            } else {
                icon.iconType = 158;
                self.premiumLogo = NO;
            }
        }
    } else if (mode == 0) {
        self.premiumLogo = NO;
    }
    %orig(renderer);
}

- (UIImage *)defaultLogoImage {
    if (INTFORVAL(YTLogoIndex) == 0) {
        return YMCustomTopbarLogoImage(YMIsDarkLogoStyle(self));
    }
    return %orig;
}

- (void)updateLogoWithImage:(UIImage *)image needsRescaling:(BOOL)needsRescaling withYoodle:(BOOL)withYoodle {
    if (INTFORVAL(YTLogoIndex) == 0 && !withYoodle) {
        %orig(YMCustomTopbarLogoImage(YMIsDarkLogoStyle(self)), NO, NO);
        return;
    }
    %orig(image, needsRescaling, withYoodle);
}
%end

// Hide Navigation Bar Buttons
%hook YTRightNavigationButtons
- (void)layoutSubviews {
    %orig;
    if (IS_ENABLED(HideNoti) && self.notificationButton != nil) self.notificationButton.hidden = YES;
    if (IS_ENABLED(HideSearch) && self.searchButton != nil) self.searchButton.hidden = YES;
    if (IS_ENABLED(HideMessages) && [self respondsToSelector:@selector(connectionsInboxButton)] && self.connectionsInboxButton != nil) self.connectionsInboxButton.hidden = YES;
    if (IS_ENABLED(HideCastButtonNav) && self.MDXButton != nil) self.MDXButton.hidden = YES;
    for (YTQTMButton *button in self.visibleButtons) {
        if (IS_ENABLED(HideVoiceSearch) && [button.accessibilityLabel isEqualToString:NSLocalizedString(@"search.voice.access", nil)]) button.hidden = YES;
        else if (IS_ENABLED(HideShareButtonNav)) {
            YTIButtonRenderer *renderer = [button valueForKey:@"_buttonRenderer"];
            if (renderer == nil) continue;
            else if (renderer.icon.iconType == YT_SETTINGS_SHARE_CAIRO) button.hidden = YES;
        }
    }
}
%end

%hook YTNavigationBarTitleView
- (void)setCustomView:(UIView *)view {
    if (INTFORVAL(YTLogoIndex) == 3 && view && [view.accessibilityIdentifier isEqualToString:@"id.youtube.logo"]) return;
    %orig;
}
%end

%hook YTHeaderViewController
- (void)viewWillAppear:(BOOL)animated {
    %orig;
    if (IS_ENABLED(StickyNavBar)) ((YTHeaderView *)self.view).stickyNavHeaderEnabled = YES;
}
%end
