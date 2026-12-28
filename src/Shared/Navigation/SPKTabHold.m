#import "SPKTabHold.h"

#import "../../Utils.h"
#import "SPKTabConfiguration.h"

NSString *const SPKTabHoldInstagram = @"instagram";
NSString *const SPKTabHoldPrimeGram = @"primegram";
NSString *const SPKTabHoldLibrary = @"library";
NSString *const SPKTabHoldGallery = @"gallery";
NSString *const SPKTabHoldCopiedLink = @"link";

NSNotificationName const SPKTabHoldDidChangeNotification = @"SPKTabHoldDidChangeNotification";

// The order in which a tab takes over a shortcut.
static NSArray<NSString *> *SPKTabHoldPriority(void) {
    return @[
        SPKTabIdentifierFeed, SPKTabIdentifierClips, SPKTabIdentifierDirect,
        SPKTabIdentifierCreate, SPKTabIdentifierSearch, SPKTabIdentifierProfile
    ];
}

NSString *SPKTabHoldPreferenceKey(NSString *identifier) {
    if ([identifier isEqualToString:SPKTabIdentifierFeed]) return @"interface_hold_feed_tab";
    if ([identifier isEqualToString:SPKTabIdentifierClips]) return @"interface_hold_reels_tab";
    if ([identifier isEqualToString:SPKTabIdentifierDirect]) return @"interface_hold_msgs_tab";
    if ([identifier isEqualToString:SPKTabIdentifierSearch]) return @"interface_hold_explore_tab";
    if ([identifier isEqualToString:SPKTabIdentifierProfile]) return @"interface_hold_profile_tab";
    if ([identifier isEqualToString:SPKTabIdentifierCreate]) return @"interface_hold_create_tab";
    return @"";
}

static NSString *SPKTabHoldSavedChoice(NSString *identifier) {
    NSString *choice = [SPKUtils getStringPref:SPKTabHoldPreferenceKey(identifier)];
    return choice.length > 0 ? choice : SPKTabHoldInstagram;
}

NSDictionary<NSString *, NSString *> *SPKTabHoldChoices(NSArray<NSString *> *tabs) {
    NSMutableDictionary<NSString *, NSString *> *choices = [NSMutableDictionary dictionary];
    BOOL hiddenTabOpensPrimeGram = NO;
    NSString *first = nil;
    for (NSString *tab in SPKTabHoldPriority()) {
        NSString *choice = SPKTabHoldSavedChoice(tab);
        if ([tabs containsObject:tab]) {
            choices[tab] = choice;
            first = first ?: tab;
        } else if ([choice isEqualToString:SPKTabHoldPrimeGram]) {
            hiddenTabOpensPrimeGram = YES;
        }
    }
    if (first && hiddenTabOpensPrimeGram && ![choices.allValues containsObject:SPKTabHoldPrimeGram])
        choices[first] = SPKTabHoldPrimeGram;
    return choices;
}

void SPKSetTabHoldChoice(NSString *choice, NSString *identifier, NSArray<NSString *> *tabs) {
    // A tab that had taken over for a hidden one is free to open something else.
    for (NSString *tab in SPKTabHoldPriority()) {
        if (![tabs containsObject:tab] && [SPKTabHoldSavedChoice(tab) isEqualToString:SPKTabHoldPrimeGram])
            SPKPreferenceSetObject(SPKTabHoldInstagram, SPKTabHoldPreferenceKey(tab));
    }
    SPKPreferenceSetObject(choice, SPKTabHoldPreferenceKey(identifier));
    [NSNotificationCenter.defaultCenter postNotificationName:SPKTabHoldDidChangeNotification object:nil];
}

NSArray<NSString *> *SPKTabsOnScreen(void) {
    NSString *layout = SPKNormalizedTabLayout([SPKUtils getStringPref:SPKPrefTabLayout]);
    // Saved uses the place of a hidden tab, which can then be held.
    NSString *savedCarrier = SPKEffectiveSavedCarrier();
    NSMutableArray<NSString *> *tabs = [NSMutableArray array];
    for (NSString *tab in SPKTabHoldPriority()) {
        BOOL hidden = [SPKUtils getBoolPref:SPKTabHidePreferenceKey(tab)] && ![tab isEqualToString:savedCarrier];
        if (SPKTabOccupiesBarSlot(tab, layout) && !hidden)
            [tabs addObject:tab];
    }
    return tabs;
}

NSString *SPKTabHoldAction(NSString *identifier) {
    NSString *choice = SPKTabHoldChoices(SPKTabsOnScreen())[identifier] ?: SPKTabHoldInstagram;
    // With PrimeGram off in Tools, only the ways into it stay.
    if ([choice isEqualToString:SPKTabHoldCopiedLink] && [SPKUtils getBoolPref:@"tools_disable_all"])
        return SPKTabHoldInstagram;
    return choice;
}

#pragma mark - Migration

void SPKMigrateTabHoldIfNeeded(void) {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSString *primeGramKey = @"tools_settings_shortcut", *galleryKey = @"gallery_quick_access_tab", *linkKey = @"interface_open_clipboard_link";
    NSNumber *primeGram = [defaults objectForKey:primeGramKey], *link = [defaults objectForKey:linkKey];
    NSString *gallery = [defaults objectForKey:galleryKey];
    if (!primeGram && !gallery && !link)
        return;

    NSDictionary<NSString *, NSString *> *tabs = @{
        @"mainfeed-tab" : SPKTabIdentifierFeed,
        @"reels-tab" : SPKTabIdentifierClips,
        @"direct-inbox-tab" : SPKTabIdentifierDirect,
        @"camera-tab" : SPKTabIdentifierCreate,
        @"explore-tab" : SPKTabIdentifierSearch,
        @"profile-tab" : SPKTabIdentifierProfile
    };
    NSString *galleryTab = tabs[gallery ?: @"direct-inbox-tab"];
    NSMutableDictionary<NSString *, NSString *> *choices = [NSMutableDictionary dictionary];
    if (!link || link.boolValue)
        choices[SPKTabIdentifierSearch] = SPKTabHoldCopiedLink;
    if (galleryTab)
        choices[galleryTab] = SPKTabHoldGallery;
    // The Gallery moved between Messages and Create with the layout, so both keep it.
    if ([galleryTab isEqualToString:SPKTabIdentifierDirect] || [galleryTab isEqualToString:SPKTabIdentifierCreate])
        choices[SPKTabIdentifierDirect] = choices[SPKTabIdentifierCreate] = SPKTabHoldGallery;
    if (primeGram.boolValue) {
        // PrimeGram went first, and the Gallery took the next tab.
        NSArray<NSString *> *onScreen = SPKTabsOnScreen();
        if (onScreen.count > 1 && [choices[onScreen.firstObject] isEqualToString:SPKTabHoldGallery])
            choices[onScreen[1]] = SPKTabHoldGallery;
        choices[SPKTabIdentifierFeed] = SPKTabHoldPrimeGram;
    }

    for (NSString *tab in SPKTabHoldPriority())
        [defaults setObject:choices[tab] ?: SPKTabHoldInstagram forKey:SPKTabHoldPreferenceKey(tab)];
    for (NSString *key in @[ primeGramKey, galleryKey, linkKey ])
        [defaults removeObjectForKey:key];
}
