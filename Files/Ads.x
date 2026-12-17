#import "Headers.h"

static const void *kFilteredSectionKey = &kFilteredSectionKey;

// Marks a section as processed (skipped on later passes); always returns NO (keep).
static BOOL ymKeepSection(GPBMessage *sectionRenderer) {
    objc_setAssociatedObject(sectionRenderer, kFilteredSectionKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return NO;
}

// YouTube-X (https://github.com/PoomSmart/YouTube-X)
static BOOL isProductList(YTICommand *command) {
    if ([command respondsToSelector:@selector(yt_showEngagementPanelEndpoint)]) {
        YTIShowEngagementPanelEndpoint *endpoint = [command yt_showEngagementPanelEndpoint];
        return [endpoint.identifier.tag isEqualToString:@"PAproduct_list"];
    }
    return NO;
}

// Fast raw protobuf wire-byte substring matching via SIMD memmem() — avoids
// GPBMessage -description hex-dumping and NSRegularExpression overhead on the main thread.
static inline BOOL ymBytesContain(const uint8_t *bytes, size_t len, const char *needle, size_t nlen) {
    return bytes && len >= nlen && memmem(bytes, len, needle, nlen) != NULL;
}

#define YM_HAS(b, l, s) ymBytesContain((b), (l), (s), sizeof(s) - 1)

static BOOL ymBytesMatchPost(const uint8_t *bytes, size_t len) {
    if (!YM_HAS(bytes, len, "post_")) return NO;
    return YM_HAS(bytes, len, "_post_root")
        || YM_HAS(bytes, len, "_post_responsive_root")
        || YM_HAS(bytes, len, "post_base_wrapper")
        || YM_HAS(bytes, len, "backstage_post.eml");
}

// Fast SIMD check for Shorts shelves, 4-Short Home grids, and Shorts lockups.
static BOOL ymBytesMatchShorts(const uint8_t *bytes, size_t len) {
    if (!bytes || len < 10) return NO;
    if (YM_HAS(bytes, len, "shorts")) {
        if (YM_HAS(bytes, len, "shorts_shelf")
            || YM_HAS(bytes, len, "shorts_video_cell")
            || YM_HAS(bytes, len, "shorts_lockup")
            || YM_HAS(bytes, len, "shorts_grid")
            || YM_HAS(bytes, len, "shorts-shelf-item")
            || (YM_HAS(bytes, len, "shelf_header.eml") && YM_HAS(bytes, len, "youtube_shorts"))) {
            return YES;
        }
    }
    return YM_HAS(bytes, len, "video_lockup_overlay")
        || YM_HAS(bytes, len, "reel_shelf")
        || YM_HAS(bytes, len, "reel_multi_format_link");
}

// Throttle feed posts when HideFeedPost is off: keep 1 in 5 (~80% fewer, still occasional).
static BOOL ymShouldDropPost(BOOL hideFeedPost, BOOL allowPostThrottle) {
    if (hideFeedPost) return YES;
    if (!allowPostThrottle) return NO;
    static NSUInteger sYMFeedPostSeen = 0;
    return (++sYMFeedPostSeen % 5) != 0;
}

static BOOL ymBytesMatchAd(const uint8_t *bytes, size_t len) {
    if (!bytes || len < 9) return NO;
    if (YM_HAS(bytes, len, "_layout")) {
        if (YM_HAS(bytes, len, "carousel_footered_layout")
            || YM_HAS(bytes, len, "carousel_headered_layout")
            || YM_HAS(bytes, len, "full_width_portrait_image_layout")
            || YM_HAS(bytes, len, "full_width_square_image_layout")
            || YM_HAS(bytes, len, "grid_ads_image_layout")
            || YM_HAS(bytes, len, "landscape_image_wide_button_layout")
            || YM_HAS(bytes, len, "square_image_layout")
            || YM_HAS(bytes, len, "text_image_button_layout")
            || YM_HAS(bytes, len, "video_display_full_layout")
            || YM_HAS(bytes, len, "video_display_full_buttoned_layout")) {
            return YES;
        }
    }
    if (YM_HAS(bytes, len, "brand_")) {
        if (YM_HAS(bytes, len, "brand_promo")
            || YM_HAS(bytes, len, "brand_video_shelf")
            || YM_HAS(bytes, len, "brand_video_singleton")) {
            return YES;
        }
    }
    if (YM_HAS(bytes, len, "product_")) {
        if (YM_HAS(bytes, len, "product_carousel")
            || YM_HAS(bytes, len, "product_engagement_panel")
            || YM_HAS(bytes, len, "product_item")) {
            return YES;
        }
    }
    if (YM_HAS(bytes, len, "shopping_")) {
        if (YM_HAS(bytes, len, "shopping_carousel")
            || YM_HAS(bytes, len, "shopping_item_card_list")) {
            return YES;
        }
    }
    return YM_HAS(bytes, len, "eml.expandable_metadata")
        || YM_HAS(bytes, len, "feed_ad_metadata")
        || YM_HAS(bytes, len, "post_shelf")
        || YM_HAS(bytes, len, "statement_banner")
        || YM_HAS(bytes, len, "text_search_ad");
}

static BOOL isAdRenderer(YTIElementRenderer *elementRenderer) {
    if (!elementRenderer) return NO;
    if (elementRenderer.compatibilityOptions.hasAdLoggingData) return YES;
    NSData *data = [elementRenderer data];
    if (!data.length) return NO;
    return ymBytesMatchAd((const uint8_t *)data.bytes, data.length);
}

NSMutableArray <YTIItemSectionRenderer *> *filteredArrayForFeed(NSArray <YTIItemSectionRenderer *> *array, BOOL allowPostThrottle) {
    const BOOL removeAds = IS_ENABLED(RemoveAds);
    const BOOL hideShorts = IS_ENABLED(HideShortsShelf);
    const BOOL keepShortsSub = IS_ENABLED(KeepShortsSubscript);
    const BOOL hideShortsHistory = IS_ENABLED(HideShortsHistory);
    const BOOL hideFeedPost = IS_ENABLED(HideFeedPost);
    const BOOL checkPosts = hideFeedPost || allowPostThrottle;
    const BOOL hidePlayables = IS_ENABLED(HidePlayables);
    const BOOL hideHoriShelf = IS_ENABLED(HideHoriShelf);
    const BOOL hideCommuGuide = IS_ENABLED(HideCommuGuide);
    const BOOL hideGenMusic = IS_ENABLED(HideGenMusicShelf);
    const BOOL hideSurveys = IS_ENABLED(HideSurveys);
    const BOOL hideComments = IS_ENABLED(HideCommentsSection);

    Class shelfClass = %c(YTIShelfRenderer);
    Class itemSectionClass = %c(YTIItemSectionRenderer);
    Class reelShelfClass = %c(YTIReelShelfRenderer);

    NSMutableArray <YTIItemSectionRenderer *> *newArray = [array mutableCopy];
    NSIndexSet *removeIndexes = [newArray indexesOfObjectsPassingTest:^BOOL(YTIItemSectionRenderer *sectionRenderer, NSUInteger idx, BOOL *stop) {
        if (objc_getAssociatedObject(sectionRenderer, kFilteredSectionKey)) return NO;
        if (hideShorts && reelShelfClass && [sectionRenderer isKindOfClass:reelShelfClass]) {
            return YES;
        }
        if ([sectionRenderer isKindOfClass:shelfClass]) {
            NSData *data = [sectionRenderer data];
            const uint8_t *bytes = (const uint8_t *)data.bytes;
            size_t len = data.length;
            if (YM_HAS(bytes, len, "community-tab-chip-posts-section")) return ymKeepSection(sectionRenderer);
            if (hideShorts) {
                if (keepShortsSub && YM_HAS(bytes, len, "subscriptions-shorts-shelf-item")) return ymKeepSection(sectionRenderer);
                if (ymBytesMatchShorts(bytes, len)) return YES;
            }
            if (checkPosts && ymBytesMatchPost(bytes, len)) {
                if (ymShouldDropPost(hideFeedPost, allowPostThrottle)) return YES;
                return ymKeepSection(sectionRenderer);
            }

            // Strip ad cells from shelf carousels.
            if (removeAds) {
                NSMutableArray <YTIHorizontalListSupportedRenderers *> *itemsArray = ((YTIShelfRenderer *)sectionRenderer).content.horizontalListRenderer.itemsArray;
                if (itemsArray.count > 0) {
                    [itemsArray removeObjectsAtIndexes:[itemsArray indexesOfObjectsPassingTest:^BOOL(YTIHorizontalListSupportedRenderers *horizontalListSupportedRenderers, NSUInteger idx2, BOOL *stop2) {
                        return isAdRenderer(horizontalListSupportedRenderers.elementRenderer);
                    }]];
                }
            }
            return ymKeepSection(sectionRenderer);
        } else if ([sectionRenderer isKindOfClass:itemSectionClass]) {
            NSData *data = [sectionRenderer data];
            const uint8_t *bytes = (const uint8_t *)data.bytes;
            size_t len = data.length;
            if (YM_HAS(bytes, len, "community-tab-chip-posts-section")) return ymKeepSection(sectionRenderer);

            // Drop "SPunlimited" promo rows along with the divider in front of each.
            if (removeAds && YM_HAS(bytes, len, "SPunlimited") && YM_HAS(bytes, len, "UNLIMITED")) {
                NSMutableArray <YTIItemSectionSupportedRenderers *> *contentsArray = sectionRenderer.contentsArray;
                NSMutableIndexSet *indexesToRemove = [NSMutableIndexSet indexSet];
                __block NSUInteger lastCellDividerIndex = NSNotFound;
                [contentsArray enumerateObjectsUsingBlock:^(YTIItemSectionSupportedRenderers *item, NSUInteger idx2, BOOL *stop2) {
                    NSData *itemData = [item data];
                    const uint8_t *ib = (const uint8_t *)itemData.bytes;
                    size_t il = itemData.length;
                    if (YM_HAS(ib, il, "cell_divider.eml")) lastCellDividerIndex = idx2;
                    else if (YM_HAS(ib, il, "SPunlimited") && YM_HAS(ib, il, "UNLIMITED")) {
                        [indexesToRemove addIndex:idx2];
                        if (lastCellDividerIndex != NSNotFound) {
                            [indexesToRemove addIndex:lastCellDividerIndex];
                            lastCellDividerIndex = NSNotFound;
                        }
                    }
                }];
                [contentsArray removeObjectsAtIndexes:indexesToRemove];
                return ymKeepSection(sectionRenderer);
            }

            // History: each day is one section (day header, Shorts shelf, videos). Drop only the Shorts entries, never the section,
            // since History positions its search box and chips by section.
            const BOOL isHistoryShorts = hideShorts && YM_HAS(bytes, len, "history-shorts-shelf-item");
            if (isHistoryShorts) {
                if (hideShortsHistory) {
                    NSMutableArray <YTIItemSectionSupportedRenderers *> *items = sectionRenderer.contentsArray;
                    [items removeObjectsAtIndexes:[items indexesOfObjectsPassingTest:^BOOL(YTIItemSectionSupportedRenderers *item, NSUInteger idx2, BOOL *stop2) {
                        NSData *itemData = [item data];
                        const uint8_t *ib = (const uint8_t *)itemData.bytes;
                        size_t il = itemData.length;
                        return ymBytesMatchShorts(ib, il) || (YM_HAS(ib, il, "compact_video.eml") && YM_HAS(ib, il, "reel"));
                    }]];
                }
                return ymKeepSection(sectionRenderer);
            }

            if (hideShorts && ymBytesMatchShorts(bytes, len)) {
                const BOOL isSubsShorts = YM_HAS(bytes, len, "subscriptions-shorts-shelf-item");
                if (!(keepShortsSub && isSubsShorts)) {
                    NSMutableArray <YTIItemSectionSupportedRenderers *> *items = sectionRenderer.contentsArray;
                    if (items.count <= 1) return YES;
                    [items removeObjectsAtIndexes:[items indexesOfObjectsPassingTest:^BOOL(YTIItemSectionSupportedRenderers *item, NSUInteger idx2, BOOL *stop2) {
                        NSData *itemData = [item data];
                        return ymBytesMatchShorts((const uint8_t *)itemData.bytes, itemData.length);
                    }]];
                    if (items.count == 0) return YES;
                }
            }

            if ((hidePlayables || hideHoriShelf) && YM_HAS(bytes, len, "horizontal_shelf.eml")) {
                if (hidePlayables && YM_HAS(bytes, len, "FEmini_app_destination")) return YES;
                if (hideHoriShelf && !YM_HAS(bytes, len, "UCYfdidRxbB8Qhf0Nx7ioOYw") && !YM_HAS(bytes, len, "FElibrary") && !YM_HAS(bytes, len, "mini_game_card.eml") && !YM_HAS(bytes, len, "FEplaylist_aggregation")) return YES;
            }

            if (hideCommuGuide && (YM_HAS(bytes, len, "community_guidelines.eml") || YM_HAS(bytes, len, "channel_guidelines_entry_banner.eml"))) return YES;
            if (checkPosts && ymBytesMatchPost(bytes, len)) {
                NSMutableArray <YTIItemSectionSupportedRenderers *> *items = sectionRenderer.contentsArray;
                if (items.count <= 1) {
                    if (ymShouldDropPost(hideFeedPost, allowPostThrottle)) return YES;
                } else {
                    [items removeObjectsAtIndexes:[items indexesOfObjectsPassingTest:^BOOL(YTIItemSectionSupportedRenderers *item, NSUInteger idx2, BOOL *stop2) {
                        NSData *itemData = [item data];
                        if (!ymBytesMatchPost((const uint8_t *)itemData.bytes, itemData.length)) return NO;
                        return ymShouldDropPost(hideFeedPost, allowPostThrottle);
                    }]];
                    if (items.count == 0) return YES;
                }
            }
            if (hideGenMusic && YM_HAS(bytes, len, "feed_nudge.eml")) return YES;
            if (hideSurveys && YM_HAS(bytes, len, "in_feed_survey.eml")) return YES;
            if (hideComments && YM_HAS(bytes, len, "comment-item-section") && YM_HAS(bytes, len, "comments-entry-point")) return YES;

            // Strip ad elements; drop the whole section if only the ad remains on top.
            if (removeAds) {
                NSMutableArray <YTIItemSectionSupportedRenderers *> *contentsArray = sectionRenderer.contentsArray;
                if (contentsArray.count == 1) {
                    YTIElementRenderer *first = [contentsArray firstObject].elementRenderer;
                    if (first && (first.compatibilityOptions.hasAdLoggingData || ymBytesMatchAd(bytes, len))) {
                        if (isAdRenderer(first)) return YES;
                    }
                } else if (contentsArray.count > 1) {
                    [contentsArray removeObjectsAtIndexes:[contentsArray indexesOfObjectsPassingTest:^BOOL(YTIItemSectionSupportedRenderers *sectionSupportedRenderers, NSUInteger idx2, BOOL *stop2) {
                        return isAdRenderer(sectionSupportedRenderers.elementRenderer);
                    }]];
                    if (isAdRenderer([contentsArray firstObject].elementRenderer)) return YES;
                }
            }
            return ymKeepSection(sectionRenderer);
        }

        return ymKeepSection(sectionRenderer);
    }];
    [newArray removeObjectsAtIndexes:removeIndexes];
    return newArray;
}

NSMutableArray <YTIItemSectionRenderer *> *filteredArray(NSArray <YTIItemSectionRenderer *> *array) {
    return filteredArrayForFeed(array, YES);
}

// Filter new ads
%hook YTIElementRenderer
- (NSData *)elementData {
    if (self.compatibilityOptions.hasAdLoggingData) return nil;
    return %orig;
}
%end

%hook YTPlayerResponse
%new(@@:)
- (NSMutableArray *)playerAdsArray { return [NSMutableArray array]; }
%new(@@:)
- (NSMutableArray *)adSlotsArray { return [NSMutableArray array]; }
%end

%hook YTIClientMdxGlobalConfig
%new(B@:)
- (BOOL)enableSkippableAd { return YES; }
%end

%hook YTAdShieldUtils
+ (id)spamSignalsDictionary { return @{}; }
+ (id)spamSignalsDictionaryWithoutIDFA { return @{}; }
%end

%hook YTDataUtils
+ (id)spamSignalsDictionary { return @{ @"ms": @"" }; }
+ (id)spamSignalsDictionaryWithoutIDFA { return @{}; }
%end

%hook YTAdsInnerTubeContextDecorator
- (void)decorateContext:(id)context {}
%end

%hook YTAccountScopedAdsInnerTubeContextDecorator
- (void)decorateContext:(id)context {}
// 21.45 only: still a class here, already with the two-argument form.
- (void)decorateContext:(id)context serviceType:(NSInteger)serviceType {}
%end

// 21.45+: the two above became protocols; the classes are the Impls, with decorateContext:serviceType:.
%hook YTAdsInnerTubeContextDecoratorImpl
- (void)decorateContext:(id)context serviceType:(NSInteger)serviceType {}
- (void)decorateContextWithAdShieldSignals:(id)arg {}
- (void)decorateContextWithIDFA:(id)arg {}
%end

%hook YTAccountScopedAdsInnerTubeContextDecoratorImpl
- (void)decorateContext:(id)context serviceType:(NSInteger)serviceType {}
- (void)decorateContextWithAdShieldSignals:(id)arg {}
- (void)decorateContextWithIDFA:(id)arg {}
%end

%hook YTLocalPlaybackController
- (id)createAdsPlaybackCoordinator { return nil; }
%end

%hook MDXSession
- (void)adPlaying:(id)ad {}
%end

%hook MDXSessionImpl
- (void)adPlaying:(id)ad {}
%end

static BOOL isAdsReelContentModel(YTReelContentModel *model) {
    if ([model isKindOfClass:%c(YTReelNonVideoContentModel)])
        return [[[(YTReelNonVideoContentModel *)model renderer].customData description] containsString:@"YTIReelNonVideoAdsCustomData_reelNonVideoAdsCustomData"];
    else if ([model isKindOfClass:%c(YTReelModel)])
        return ((YTReelModel *)model).isAdVideo || ([model respondsToSelector:@selector(isStackedCardsPromoVideo)] && ((YTReelModel *)model).isStackedCardsPromoVideo);
    return NO;
}

// 9 is Playables ads, 10 posts
%hook YTReelDataSource
- (YTReelContentModel *)makeContentModelForEntry:(id)entry {
    YTReelContentModel *model = %orig;
    if (isAdsReelContentModel(model)) return nil;
    else if ([model isKindOfClass:%c(YTReelModel)]) {
        if (((YTReelModel *)model).videoType == 10 && IS_ENABLED(RemoveShortsPosts)) return nil;
        else if ((((YTReelModel *)model).isLiveVideo || ((YTReelModel *)model).isLivePreviewVideo) && IS_ENABLED(RemoveShortsLive)) return nil;
    }
    return model;
}
// Moved from YTReelInfinitePlaybackDataSource (19.x only).
- (void)setReels:(NSMutableOrderedSet <YTReelContentModel *> *)reels {
    [reels removeObjectsAtIndexes:[reels indexesOfObjectsPassingTest:^BOOL(YTReelContentModel *obj, NSUInteger idx, BOOL *stop) {
        if (isAdsReelContentModel(obj)) return YES;
        else if ([obj isKindOfClass:%c(YTReelModel)]) {
            if (((YTReelModel *)obj).videoType == 10 && IS_ENABLED(RemoveShortsPosts)) return YES;
            else if ((((YTReelModel *)obj).isLiveVideo || ((YTReelModel *)obj).isLivePreviewVideo) && IS_ENABLED(RemoveShortsLive)) return YES;
        }
        return NO;
    }]];
    %orig;
}
%end

%hook YTReelContentModel
+ (YTReelContentModel *)makeContentModelForEntry:(id)entry {
    YTReelContentModel *model = %orig;
    if (isAdsReelContentModel(model)) return nil;
    else if ([model isKindOfClass:%c(YTReelModel)]) {
        if (((YTReelModel *)model).videoType == 10 && IS_ENABLED(RemoveShortsPosts)) return nil;
        else if ((((YTReelModel *)model).isLiveVideo || ((YTReelModel *)model).isLivePreviewVideo) && IS_ENABLED(RemoveShortsLive)) return nil;
    }
    return model;
}
%end

%hook YTReelInfinitePlaybackDataSource
- (YTReelContentModel *)makeContentModelForEntry:(id)entry {
    YTReelContentModel *model = %orig;
    if (isAdsReelContentModel(model)) return nil;
    else if ([model isKindOfClass:%c(YTReelModel)]) {
        if (((YTReelModel *)model).videoType == 10 && IS_ENABLED(RemoveShortsPosts)) return nil;
        else if ((((YTReelModel *)model).isLiveVideo || ((YTReelModel *)model).isLivePreviewVideo) && IS_ENABLED(RemoveShortsLive)) return nil;
    }
    return model;
}
- (void)setReels:(NSMutableOrderedSet <YTReelContentModel *> *)reels {
    [reels removeObjectsAtIndexes:[reels indexesOfObjectsPassingTest:^BOOL(YTReelContentModel *obj, NSUInteger idx, BOOL *stop) {
        if (isAdsReelContentModel(obj)) return YES;
        else if ([obj isKindOfClass:%c(YTReelModel)]) {
            if (((YTReelModel *)obj).videoType == 10 && IS_ENABLED(RemoveShortsPosts)) return YES;
            else if ((((YTReelModel *)obj).isLiveVideo || ((YTReelModel *)obj).isLivePreviewVideo) && IS_ENABLED(RemoveShortsLive)) return YES;
        }
        return NO;
    }]];
    %orig;
}
%end

%hook YTWatchNextResponseViewController
- (void)loadWithModel:(YTIWatchNextResponse *)model {
    YTICommand *onUiReady = model.onUiReady;
    if ([onUiReady respondsToSelector:@selector(yt_commandExecutorCommand)]) {
        YTICommandExecutorCommand *commandExecutorCommand = [onUiReady yt_commandExecutorCommand];
        NSMutableArray <YTICommand *> *commandsArray = commandExecutorCommand.commandsArray;
        [commandsArray removeObjectsAtIndexes:[commandsArray indexesOfObjectsPassingTest:^BOOL(YTICommand *command, NSUInteger idx, BOOL *stop) {
            return isProductList(command);
        }]];
    }
    if (isProductList(onUiReady)) model.onUiReady = nil;
    %orig;
}
%end

%hook YTMainAppVideoPlayerOverlayViewController
- (void)playerOverlayProvider:(YTPlayerOverlayProvider *)provider didInsertPlayerOverlay:(YTPlayerOverlay *)overlay {
    NSString *iden = [overlay overlayIdentifier];
    if ([iden isEqualToString:@"player_overlay_product_in_video"] || [iden isEqualToString:@"player_overlay_timely_shelf"]) return;
    else if ([iden isEqualToString:@"player_overlay_paid_content"] && IS_ENABLED(HidePaidPromoOverlay)) return;
    %orig;
}
%end

%hook YTIPlayerCueRangeSet
- (NSMutableArray *)playerCueRangesArray {
    if (self.cueRangeSetIdentifier == 16) return [NSMutableArray array];
    return %orig;
}
%end

%hook YTWatchFloatingMiniplayerBadgeView
- (void)didMoveToWindow {
    %orig;
    if (IS_ENABLED(HidePaidPromoOverlay)) {
        UIView *badge = [self valueForKey:@"_overlayBadge"];
        if (badge) [badge removeFromSuperview];
    }
}
%end

void YouModFilterAdsDisplayView(_ASDisplayView *view, NSString *iden, UIViewController *controller) {
    if (iden.length > 0) {
        if ([iden isEqualToString:@"eml.expandable_metadata.vpp"]) {
            _ASDisplayView *spview = (_ASDisplayView *)view.superview;
            ASDisplayNode *node = spview.keepalive_node;
            [node removeYogaChild:node.yogaChildren.firstObject];
            [view removeFromSuperview];
            return;
        }
        if (IS_ENABLED(HideCommentsPreview) && [iden isEqualToString:@"id.ui.comments_entry_point_teaser"]) {
            view.hidden = YES;
            return;
        }
    }
    if ([controller isKindOfClass:%c(YTPageHeaderViewController)] && [view.accessibilityLabel containsString:@"Premium"]) {
        _ASDisplayView *spview = (_ASDisplayView *)view.superview;
        ASDisplayNode *node = spview.keepalive_node;
        if (node.yogaChildren.count == 1) node = node.yogaChildren[0];
        [node removeYogaChild:node.yogaChildren.lastObject];
        [view removeFromSuperview];
    }
}

void YouModRemoveDrawerAds(YTELMViewController *self) {
    UIView *coll = nil;
    for (UIView *view in self.view.subviews) {
        if ([view isKindOfClass:%c(ASCollectionView)]) {
            coll = view;
            break;
        }
    }
    if (coll == nil) return;
    _ASCollectionViewCell *premiumCell = nil;
    for (_ASCollectionViewCell *vc in coll.subviews) {
        if ([vc isKindOfClass:%c(_ASCollectionViewCell)]) {
            UIView *svtemp = vc.subviews[0];
            while (svtemp != nil && svtemp.subviews.count == 1) {
                svtemp = svtemp.subviews[0];
            }
            if ([svtemp.accessibilityLabel containsString:@"Premium"]) {
                premiumCell = vc;
                break;
            }
        }
    }
    if (premiumCell == nil) return;
    ASDisplayNode *node = premiumCell.node;
    for (ASDisplayNode *child in node.yogaChildren) [node removeYogaChild:child];
    [premiumCell removeFromSuperview];
}

// NoYTPremium - @PoomSmart https://github.com/PoomSmart/NoYTPremium
// Alert
%hook YTCommerceEventGroupHandler
- (void)addEventHandlers {}
%end

// Full-screen
%hook YTInterstitialPromoEventGroupHandler
- (void)addEventHandlers {}
%end

%hook YTPromosheetEventGroupHandler
- (void)addEventHandlers {}
%end

%hook YTPromoThrottleController
- (BOOL)canShowThrottledPromo { return NO; }
- (BOOL)canShowThrottledPromoWithFrequencyCap:(id)arg1 { return NO; }
- (BOOL)canShowThrottledPromoWithFrequencyCaps:(id)arg1 { return NO; }
%end

%hook YTPromoThrottleControllerImpl
- (BOOL)canShowThrottledPromo { return NO; }
- (BOOL)canShowThrottledPromoWithFrequencyCap:(id)arg1 { return NO; }
- (BOOL)canShowThrottledPromoWithFrequencyCaps:(id)arg1 { return NO; }
%end

%hook YTIShowFullscreenInterstitialCommand
- (BOOL)shouldThrottleInterstitial {
    if (self.hasModalClientThrottlingRules) self.modalClientThrottlingRules.oncePerTimeWindow = YES;
    return %orig;
}
%end

// Settings
%hook YTSettingsSectionItemManager
- (void)updatePremiumEarlyAccessSectionWithEntry:(id)arg {}
- (void)updateUnlimitedSectionWithEntry:(id)arg {}
%end

%hook YTSettingsSectionController
- (NSArray <YTSettingsSectionItem *> *)items {
    NSArray <YTSettingsSectionItem *> *orig = %orig;
    if (orig && orig.count > 0) {
        for (YTSettingsSectionItem *item in orig) {
            if ([item.categoryId integerValue] == 31) {
                [orig removeObject:item];
                break;
            }
        }
    }
    return orig;
}
%end

// Survey
%hook YTSurveyController
- (void)showSurveyWithRenderer:(id)arg1 surveyParentResponder:(id)arg2 {}
%end

%hook YTMealbarPromoController
- (void)showMealbarPromoWithEvent:(id)event {}
%end

%hook YTPromosheetController
- (void)presentPromosheetWithEvent:(id)event {}
%end

// Route Playables ad responses through the command's existing no-ad fallback.
static BOOL hasMiniAppAd(YTIGetMiniAppAdsResponse *response) {
    return response && (response.hasAdCommand || response.hasDisplayAdViewModel);
}

%hook YTShowMiniAppAdCommandHandlerImpl
// Up to 21.47.
- (void)handleGetMiniAppAdsResponse:(YTIGetMiniAppAdsResponse *)response model:(id)model miniAppContext:(id)context triggerType:(int)type rewardId:(id)rewardId messageID:(id)messageID sender:(id)sender completionBlock:(id)block {
    if (hasMiniAppAd(response)) return;
    %orig;
}
// 21.49+: the method above was renamed, and a second path with the source web view was added.
- (void)legacyHandleGetMiniAppAdsResponse:(YTIGetMiniAppAdsResponse *)response model:(id)model miniAppContext:(id)context triggerType:(int)type rewardId:(id)rewardId messageID:(id)messageID sender:(id)sender completionBlock:(id)block {
    if (hasMiniAppAd(response)) return;
    %orig;
}
- (void)handleGetMiniAppAdsResponse:(YTIGetMiniAppAdsResponse *)response model:(id)model miniAppContext:(id)context triggerType:(int)type rewardId:(id)rewardId messageID:(id)messageID sender:(id)sender sourceWebViewController:(id)webViewController hasSourceWebView:(BOOL)hasWebView completionBlock:(id)block {
    if (hasMiniAppAd(response)) return;
    %orig;
}
%end

%ctor {
    [[NSUserDefaults standardUserDefaults] registerDefaults:@{
        RemoveAds: @YES
    }];
    if (!IS_ENABLED(RemoveAds)) return;
    %init;
}
