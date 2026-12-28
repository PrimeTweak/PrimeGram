#import "SPKMobileConfigOverrides.h"

#import <mach-o/dyld.h>
#import <mach-o/getsect.h>
#import <objc/runtime.h>
#import <stdatomic.h>
#import <substrate.h>

#import "../../Utils.h"

// MARK: - Instagram's table

// One line of the table. The number is built from its group, index, slot and type.
typedef struct {
    unsigned long long param;
    uint16_t type;
    uint16_t group;
    NSUInteger matches;
    BOOL conflict;
} SPKMCParamLookup;

static void SPKMCScanRows(const uint8_t *data, size_t size, uint32_t config, const SPKMobileConfigParamSpec *specs,
                          size_t count, SPKMCParamLookup *lookups) {
    if (!data || size < 40)
        return;
    const uint32_t *words = (const uint32_t *)data;
    size_t wordCount = size / sizeof(uint32_t);
    for (size_t k = 9; k < wordCount; k++) {
        if (words[k] != config)
            continue;
        const uint32_t *row = words + k - 9;
        if (row[0] != row[2])
            continue;
        uint32_t index = row[4];
        const uint16_t *specifier = (const uint16_t *)(row + 5);
        uint16_t group = specifier[0], rowIndex = specifier[1], slot = specifier[2], type = specifier[3];
        if (rowIndex != index || type < 1 || type > 4)
            continue;
        for (size_t i = 0; i < count; i++) {
            if (specs[i].index != index)
                continue;
            unsigned long long param = ((unsigned long long)(0x80 | type) << 48) |
                                       ((unsigned long long)group << 32) | ((unsigned long long)index << 16) | slot;
            if (lookups[i].matches && lookups[i].param != param)
                lookups[i].conflict = YES;
            lookups[i].param = param;
            lookups[i].type = type;
            lookups[i].group = group;
            lookups[i].matches++;
        }
    }
}

BOOL SPKMobileConfigResolveParams(uint32_t config, const SPKMobileConfigParamSpec *specs, size_t count,
                                  unsigned long long *outParams) {
    if (!specs || !outParams || count == 0)
        return NO;
    for (size_t i = 0; i < count; i++)
        outParams[i] = 0;
    SPKMCParamLookup *lookups = (SPKMCParamLookup *)calloc(count, sizeof(SPKMCParamLookup));
    if (!lookups)
        return NO;

    // Looked for in each file of the app.
    uint32_t imageCount = _dyld_image_count();
    for (uint32_t i = 0; i < imageCount; i++) {
        const char *name = _dyld_get_image_name(i);
        if (!name)
            continue;
        BOOL isShared = strstr(name, "/FBSharedFramework.framework/FBSharedFramework") != NULL;
        BOOL isMain = i == 0 && strstr(name, ".app/") != NULL;
        if (!isShared && !isMain)
            continue;
        const struct mach_header_64 *header = (const struct mach_header_64 *)_dyld_get_image_header(i);
        unsigned long size = 0;
        const uint8_t *data = getsectiondata(header, "__DATA_CONST", "__const", &size);
        SPKMCScanRows(data, size, config, specs, count, lookups);
        data = getsectiondata(header, "__TEXT", "__const", &size);
        SPKMCScanRows(data, size, config, specs, count, lookups);
    }

    BOOL valid = YES;
    for (size_t i = 0; i < count; i++) {
        SPKMCParamLookup lookup = lookups[i];
        if (!lookup.matches || lookup.conflict || lookup.type != specs[i].type || lookup.group != lookups[0].group) {
            valid = NO;
        }
    }
    if (valid) {
        for (size_t i = 0; i < count; i++) {
            outParams[i] = lookups[i].param;
        }
    }
    free(lookups);
    return valid;
}

// MARK: - Answers

// A short list, since it is read very often.
#define SPK_MC_MAX_OVERRIDES 32

typedef struct {
    unsigned long long param;
    __unsafe_unretained NSString *prefKey;
    SPKMobileConfigParamType type;
    BOOL boolValue;
    long long integerValue;
    double doubleValue;
} SPKMCOverride;

static SPKMCOverride sSPKMCOverrides[SPK_MC_MAX_OVERRIDES];
static _Atomic size_t sSPKMCOverrideCount = 0;

static const SPKMCOverride *SPKMCActiveOverride(unsigned long long param, SPKMobileConfigParamType type) {
    size_t count = atomic_load_explicit(&sSPKMCOverrideCount, memory_order_acquire);
    for (size_t i = 0; i < count; i++) {
        const SPKMCOverride *entry = &sSPKMCOverrides[i];
        // The setting is read only for a feature of the list.
        if (entry->param != param || entry->type != type)
            continue;
        if ([SPKUtils getBoolPref:entry->prefKey])
            return entry;
    }
    return NULL;
}

// MARK: - Hooks

static BOOL SPKMCClassOwnsMethod(Class cls, SEL selector) {
    BOOL owns = NO;
    unsigned int count = 0;
    Method *methods = class_copyMethodList(cls, &count);
    for (unsigned int i = 0; i < count; i++) {
        if (method_getName(methods[i]) == selector) {
            owns = YES;
            break;
        }
    }
    free(methods);
    return owns;
}

typedef NS_ENUM(NSInteger, SPKMCReadShape) {
    SPKMCReadShapePlain,
    SPKMCReadShapeDefault,
    SPKMCReadShapeOptions,
    SPKMCReadShapeOptionsAndDefault,
};

static id SPKMCBoolBlock(SPKMCReadShape shape, SEL sel, IMP *orig) {
    switch (shape) {
    case SPKMCReadShapePlain:
        return ^BOOL(id self, unsigned long long param) {
            const SPKMCOverride *entry = SPKMCActiveOverride(param, SPKMobileConfigParamTypeBool);
            if (entry)
                return entry->boolValue;
            return ((BOOL (*)(id, SEL, unsigned long long))*orig)(self, sel, param);
        };
    case SPKMCReadShapeDefault:
        return ^BOOL(id self, unsigned long long param, BOOL fallback) {
            const SPKMCOverride *entry = SPKMCActiveOverride(param, SPKMobileConfigParamTypeBool);
            if (entry)
                return entry->boolValue;
            return ((BOOL (*)(id, SEL, unsigned long long, BOOL))*orig)(self, sel, param, fallback);
        };
    case SPKMCReadShapeOptions:
        return ^BOOL(id self, unsigned long long param, id options) {
            const SPKMCOverride *entry = SPKMCActiveOverride(param, SPKMobileConfigParamTypeBool);
            if (entry)
                return entry->boolValue;
            return ((BOOL (*)(id, SEL, unsigned long long, id))*orig)(self, sel, param, options);
        };
    case SPKMCReadShapeOptionsAndDefault:
        return ^BOOL(id self, unsigned long long param, id options, BOOL fallback) {
            const SPKMCOverride *entry = SPKMCActiveOverride(param, SPKMobileConfigParamTypeBool);
            if (entry)
                return entry->boolValue;
            return ((BOOL (*)(id, SEL, unsigned long long, id, BOOL))*orig)(self, sel, param, options, fallback);
        };
    }
    return nil;
}

static id SPKMCIntegerBlock(SPKMCReadShape shape, SEL sel, IMP *orig) {
    switch (shape) {
    case SPKMCReadShapePlain:
        return ^long long(id self, unsigned long long param) {
            const SPKMCOverride *entry = SPKMCActiveOverride(param, SPKMobileConfigParamTypeInteger);
            if (entry)
                return entry->integerValue;
            return ((long long (*)(id, SEL, unsigned long long))*orig)(self, sel, param);
        };
    case SPKMCReadShapeDefault:
        return ^long long(id self, unsigned long long param, long long fallback) {
            const SPKMCOverride *entry = SPKMCActiveOverride(param, SPKMobileConfigParamTypeInteger);
            if (entry)
                return entry->integerValue;
            return ((long long (*)(id, SEL, unsigned long long, long long))*orig)(self, sel, param, fallback);
        };
    case SPKMCReadShapeOptions:
        return ^long long(id self, unsigned long long param, id options) {
            const SPKMCOverride *entry = SPKMCActiveOverride(param, SPKMobileConfigParamTypeInteger);
            if (entry)
                return entry->integerValue;
            return ((long long (*)(id, SEL, unsigned long long, id))*orig)(self, sel, param, options);
        };
    case SPKMCReadShapeOptionsAndDefault:
        return ^long long(id self, unsigned long long param, id options, long long fallback) {
            const SPKMCOverride *entry = SPKMCActiveOverride(param, SPKMobileConfigParamTypeInteger);
            if (entry)
                return entry->integerValue;
            return ((long long (*)(id, SEL, unsigned long long, id, long long))*orig)(self, sel, param, options, fallback);
        };
    }
    return nil;
}

static id SPKMCDoubleBlock(SPKMCReadShape shape, SEL sel, IMP *orig) {
    switch (shape) {
    case SPKMCReadShapePlain:
        return ^double(id self, unsigned long long param) {
            const SPKMCOverride *entry = SPKMCActiveOverride(param, SPKMobileConfigParamTypeDouble);
            if (entry)
                return entry->doubleValue;
            return ((double (*)(id, SEL, unsigned long long))*orig)(self, sel, param);
        };
    case SPKMCReadShapeDefault:
        return ^double(id self, unsigned long long param, double fallback) {
            const SPKMCOverride *entry = SPKMCActiveOverride(param, SPKMobileConfigParamTypeDouble);
            if (entry)
                return entry->doubleValue;
            return ((double (*)(id, SEL, unsigned long long, double))*orig)(self, sel, param, fallback);
        };
    case SPKMCReadShapeOptions:
        return ^double(id self, unsigned long long param, id options) {
            const SPKMCOverride *entry = SPKMCActiveOverride(param, SPKMobileConfigParamTypeDouble);
            if (entry)
                return entry->doubleValue;
            return ((double (*)(id, SEL, unsigned long long, id))*orig)(self, sel, param, options);
        };
    case SPKMCReadShapeOptionsAndDefault:
        return ^double(id self, unsigned long long param, id options, double fallback) {
            const SPKMCOverride *entry = SPKMCActiveOverride(param, SPKMobileConfigParamTypeDouble);
            if (entry)
                return entry->doubleValue;
            return ((double (*)(id, SEL, unsigned long long, id, double))*orig)(self, sel, param, options, fallback);
        };
    }
    return nil;
}

// Every way Instagram reads a value, so all give the same answer.
static void SPKMCInstallReadHooks(void) {
    NSArray<NSString *> *classNames = @[
        @"IGMobileConfigUserSessionContextManager",
        @"IGMobileConfigSessionlessContextManager",
        @"IGMobileConfigContextManager",
        @"FBMobileConfigUserSessionContextManager",
        @"FBMobileConfigSessionlessContextManager",
        @"FBMobileConfigContextManager",
        @"FBMobileConfigContextObjcImpl",
    ];
    struct {
        const char *selector;
        SPKMCReadShape shape;
        SPKMobileConfigParamType type;
    } const getters[] = {
        {"getBool:", SPKMCReadShapePlain, SPKMobileConfigParamTypeBool},
        {"getBoolWithoutLogging:", SPKMCReadShapePlain, SPKMobileConfigParamTypeBool},
        {"getBool:withDefault:", SPKMCReadShapeDefault, SPKMobileConfigParamTypeBool},
        {"getBoolWithoutLogging:withDefault:", SPKMCReadShapeDefault, SPKMobileConfigParamTypeBool},
        {"getBool:withOptions:", SPKMCReadShapeOptions, SPKMobileConfigParamTypeBool},
        {"getBool:withOptions:withDefault:", SPKMCReadShapeOptionsAndDefault, SPKMobileConfigParamTypeBool},
        {"getInt64:", SPKMCReadShapePlain, SPKMobileConfigParamTypeInteger},
        {"getInt64:withDefault:", SPKMCReadShapeDefault, SPKMobileConfigParamTypeInteger},
        {"getInt64:withOptions:", SPKMCReadShapeOptions, SPKMobileConfigParamTypeInteger},
        {"getInt64:withOptions:withDefault:", SPKMCReadShapeOptionsAndDefault, SPKMobileConfigParamTypeInteger},
        {"getDouble:", SPKMCReadShapePlain, SPKMobileConfigParamTypeDouble},
        {"getDoubleWithoutLogging:", SPKMCReadShapePlain, SPKMobileConfigParamTypeDouble},
        {"getDouble:withDefault:", SPKMCReadShapeDefault, SPKMobileConfigParamTypeDouble},
        {"getDoubleWithoutLogging:withDefault:", SPKMCReadShapeDefault, SPKMobileConfigParamTypeDouble},
        {"getDouble:withOptions:", SPKMCReadShapeOptions, SPKMobileConfigParamTypeDouble},
        {"getDouble:withOptions:withDefault:", SPKMCReadShapeOptionsAndDefault, SPKMobileConfigParamTypeDouble},
    };

    for (NSString *className in classNames) {
        Class cls = NSClassFromString(className);
        if (!cls)
            continue;
        for (size_t i = 0; i < sizeof(getters) / sizeof(getters[0]); i++) {
            SEL sel = sel_registerName(getters[i].selector);
            if (!SPKMCClassOwnsMethod(cls, sel))
                continue;
            // Each hook keeps Instagram's own code.
            IMP *orig = (IMP *)calloc(1, sizeof(IMP));
            id block = nil;
            switch (getters[i].type) {
            case SPKMobileConfigParamTypeBool:
                block = SPKMCBoolBlock(getters[i].shape, sel, orig);
                break;
            case SPKMobileConfigParamTypeInteger:
                block = SPKMCIntegerBlock(getters[i].shape, sel, orig);
                break;
            case SPKMobileConfigParamTypeDouble:
                block = SPKMCDoubleBlock(getters[i].shape, sel, orig);
                break;
            }
            MSHookMessageEx(cls, sel, imp_implementationWithBlock(block), orig);
        }
    }
}

static void SPKMCRegister(SPKMCOverride entry) {
    if (!entry.param || !entry.prefKey)
        return;
    // Protected, in case of a call from elsewhere.
    static NSLock *lock;
    static dispatch_once_t lockOnce;
    dispatch_once(&lockOnce, ^{
        lock = [[NSLock alloc] init];
    });
    [lock lock];
    size_t count = atomic_load_explicit(&sSPKMCOverrideCount, memory_order_relaxed);
    if (count >= SPK_MC_MAX_OVERRIDES) {
        [lock unlock];
        return;
    }
    // Kept as long as the app runs.
    entry.prefKey = (__bridge NSString *)CFBridgingRetain([entry.prefKey copy]);
    sSPKMCOverrides[count] = entry;
    atomic_store_explicit(&sSPKMCOverrideCount, count + 1, memory_order_release);
    [lock unlock];

    static dispatch_once_t hooksOnce;
    dispatch_once(&hooksOnce, ^{
        SPKMCInstallReadHooks();
    });
}

void SPKMobileConfigOverrideBool(unsigned long long param, NSString *prefKey, BOOL value) {
    SPKMCRegister((SPKMCOverride){.param = param, .prefKey = prefKey, .type = SPKMobileConfigParamTypeBool, .boolValue = value});
}

void SPKMobileConfigOverrideInteger(unsigned long long param, NSString *prefKey, long long value) {
    SPKMCRegister((SPKMCOverride){.param = param, .prefKey = prefKey, .type = SPKMobileConfigParamTypeInteger, .integerValue = value});
}

void SPKMobileConfigOverrideDouble(unsigned long long param, NSString *prefKey, double value) {
    SPKMCRegister((SPKMCOverride){.param = param, .prefKey = prefKey, .type = SPKMobileConfigParamTypeDouble, .doubleValue = value});
}
