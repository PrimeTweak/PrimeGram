#import "SPKRegramImporter.h"

#import <sqlite3.h>

#import "../../Settings/SPKSettingsTransferManager.h"
#import "../../Utils.h"
#import "SPKGalleryFile.h"
#import "SPKGallerySaveMetadata.h"

#pragma mark - Enum mapping

// Regram's number for the type, else from the extension.
static SPKGalleryMediaType SPKRegramMediaType(int rgType, NSString *path) {
    switch (rgType) {
        case 1:
            return SPKGalleryMediaTypeImage;
        case 2:
            return SPKGalleryMediaTypeVideo;
        case 3:
            return SPKGalleryMediaTypeAudio;
        default:
            return [SPKGalleryFile inferMediaTypeFromFileURL:[NSURL fileURLWithPath:path ?: @""]];
    }
}

// Regram's number for the source, from 0 to 13. An unknown one is "Other"; the name of the file
// can still tell it.
static SPKGallerySource SPKRegramSource(int rgSource) {
    switch (rgSource) {
        case 1:
            return SPKGallerySourceFeed;  // feed
        case 2:
            return SPKGallerySourceStories;  // story
        case 3:
            return SPKGallerySourceDMs;  // chat
        case 4:
            return SPKGallerySourceDMs;  // story in a chat
        case 7:
            // A note belongs to the messages.
            return SPKGallerySourceDMs;
        case 5:
            return SPKGallerySourceReels;  // IGTV
        case 6:
            return SPKGallerySourceReels;  // reel
        case 8:
            return SPKGallerySourceProfile;  // profile picture
        case 9:
            return SPKGallerySourceThumbnail;  // cover of a highlight
        case 10:
            return SPKGallerySourceThumbnail;  // cover
        case 11:
            return SPKGallerySourceAudioPage;  // sound of a post
        case 12:
            return SPKGallerySourceInstants;  // Instant
        case 13:
            return SPKGallerySourceComments;  // comment
        // 0 is not said.
        default:
            return SPKGallerySourceOther;
    }
}

// The number of the post, or nil when it is another kind of name.
static NSString *SPKRegramMediaPK(NSString *mediaId) {
    if (mediaId.length == 0) {
        return nil;
    }
    NSString *head = [[mediaId componentsSeparatedByString:@"_"] firstObject];
    if (head.length == 0) {
        return nil;
    }
    NSCharacterSet *nonDigits = [[NSCharacterSet decimalDigitCharacterSet] invertedSet];
    if ([head rangeOfCharacterFromSet:nonDigits].location != NSNotFound) {
        return nil;
    }
    return head;
}

#pragma mark - Filesystem helpers

// The first file with one of these names.
static NSString *SPKRegramFindNamed(NSString *root, NSArray<NSString *> *names) {
    if (root.length == 0) {
        return nil;
    }
    NSFileManager *fm = [NSFileManager defaultManager];
    NSDirectoryEnumerator *e = [fm enumeratorAtPath:root];
    for (NSString *rel in e) {
        NSString *last = rel.lastPathComponent.lowercaseString;
        for (NSString *n in names) {
            if ([last isEqualToString:n.lowercaseString]) {
                return [root stringByAppendingPathComponent:rel];
            }
        }
    }
    return nil;
}

// The folder to read.
static NSString *SPKRegramWorkingRoot(NSURL *url) {
    NSNumber *isDir = nil;
    [url getResourceValue:&isDir forKey:NSURLIsDirectoryKey error:nil];
    if (isDir.boolValue) {
        return url.path;  // already a copy
    }
    NSString *ext = url.pathExtension.lowercaseString;
    if ([ext isEqualToString:@"zip"]) {
        return [SPKSettingsTransferManager expandZipArchiveAtURL:url error:nil];
    }
    if ([ext isEqualToString:@"sqlite"]) {
        return url.path.stringByDeletingLastPathComponent;
    }
    return nil;
}

// Finds the list of files, inside a second zip if needed.
static NSString *SPKRegramLocateSQLite(NSString *root) {
    NSString *sqlitePath = SPKRegramFindNamed(root, @[ @"MediaVault.sqlite" ]);
    if (sqlitePath) {
        return sqlitePath;
    }
    NSString *innerZip = SPKRegramFindNamed(root, @[ @"MediaVault.zip" ]);
    if (innerZip) {
        NSString *expanded = [SPKSettingsTransferManager expandZipArchiveAtURL:[NSURL fileURLWithPath:innerZip] error:nil];
        return SPKRegramFindNamed(expanded, @[ @"MediaVault.sqlite" ]);
    }
    return nil;
}

#pragma mark - SQLite read

static NSArray<NSDictionary *> *SPKRegramReadRows(NSString *sqlitePath, NSString *filesRoot) {
    sqlite3 *db = NULL;
    // Opened this way to include its latest changes.
    if (sqlite3_open(sqlitePath.fileSystemRepresentation, &db) != SQLITE_OK) {
        if (db) {
            sqlite3_close(db);
        }
        SPKLog(@"Regram", @"Could not open MediaVault.sqlite");
        return @[];
    }

    const char *sql =
        "SELECT f.ZTYPE, f.ZSOURCE, f.ZISFAVORITE, f.ZRELATIVEPATH, f.ZFOLDERPATH, "
        "f.ZMEDIACODE, f.ZMEDIAID, f.ZWIDTH, f.ZHEIGHT, f.ZDURATION, f.ZDATE, "
        "u.ZUSERNAME, u.ZFULLNAME, u.ZPK "
        "FROM ZRGVFILE f LEFT JOIN ZRGVUSER u ON f.ZUSER = u.Z_PK "
        "ORDER BY f.ZDATE";

    sqlite3_stmt *stmt = NULL;
    if (sqlite3_prepare_v2(db, sql, -1, &stmt, NULL) != SQLITE_OK) {
        SPKLog(@"Regram", @"Unexpected MediaVault schema: %s", sqlite3_errmsg(db));
        sqlite3_close(db);
        return @[];
    }

    NSFileManager *fm = [NSFileManager defaultManager];
    NSMutableArray<NSDictionary *> *rows = [NSMutableArray array];

    NSString *(^text)(int) = ^NSString *(int col) {
        const unsigned char *t = sqlite3_column_text(stmt, col);
        return t ? [NSString stringWithUTF8String:(const char *)t] : nil;
    };

    while (sqlite3_step(stmt) == SQLITE_ROW) {
        NSString *relativePath = text(3);
        if (relativePath.length == 0) {
            continue;
        }
        NSString *mediaPath = [filesRoot stringByAppendingPathComponent:relativePath];
        if (![fm fileExistsAtPath:mediaPath]) {
            continue;  // the file is missing
        }

        NSMutableDictionary *row = [NSMutableDictionary dictionary];
        row[@"type"] = @(sqlite3_column_int(stmt, 0));
        row[@"source"] = @(sqlite3_column_int(stmt, 1));
        row[@"favorite"] = @(sqlite3_column_int(stmt, 2) != 0);
        row[@"path"] = mediaPath;
        row[@"basename"] = relativePath.lastPathComponent;
        if (text(5).length) {
            row[@"mediaCode"] = text(5);
        }
        if (text(6).length) {
            row[@"mediaId"] = text(6);
        }
        if (sqlite3_column_type(stmt, 7) != SQLITE_NULL) {
            row[@"width"] = @(sqlite3_column_double(stmt, 7));
        }
        if (sqlite3_column_type(stmt, 8) != SQLITE_NULL) {
            row[@"height"] = @(sqlite3_column_double(stmt, 8));
        }
        if (sqlite3_column_type(stmt, 9) != SQLITE_NULL) {
            row[@"duration"] = @(sqlite3_column_double(stmt, 9));
        }
        if (sqlite3_column_type(stmt, 10) != SQLITE_NULL) {
            row[@"date"] = [NSDate dateWithTimeIntervalSinceReferenceDate:sqlite3_column_double(stmt, 10)];
        }
        if (text(11).length) {
            row[@"username"] = text(11);
        }
        if (text(12).length) {
            row[@"fullName"] = text(12);
        }
        if (text(13).length) {
            row[@"userPK"] = text(13);
        }
        [rows addObject:row];
    }

    sqlite3_finalize(stmt);
    sqlite3_close(db);
    return rows;
}

#pragma mark - Public reader API

@implementation SPKRegramImporter

+ (NSArray<NSDictionary *> *)vaultRowsFromPickedURL:(NSURL *)url {
    if (!url) {
        return nil;
    }
    NSString *root = SPKRegramWorkingRoot(url);
    NSString *sqlitePath = SPKRegramLocateSQLite(root);
    if (!sqlitePath) {
        return nil;  // not a Regram backup
    }
    NSString *filesRoot = [sqlitePath.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"Files"];
    NSArray<NSDictionary *> *rows = SPKRegramReadRows(sqlitePath, filesRoot);
    return rows.count > 0 ? rows : nil;
}

+ (NSString *)filePathForRow:(NSDictionary *)row {
    return row[@"path"];
}

+ (SPKGalleryMediaType)mediaTypeForRow:(NSDictionary *)row {
    return SPKRegramMediaType([row[@"type"] intValue], row[@"path"]);
}

+ (BOOL)isFavoriteRow:(NSDictionary *)row {
    return [row[@"favorite"] boolValue];
}

+ (SPKGallerySaveMetadata *)metadataForRow:(NSDictionary *)row {
    SPKGallerySaveMetadata *meta = [SPKGallerySaveMetadata new];
    meta.source = (int16_t)SPKRegramSource([row[@"source"] intValue]);
    meta.sourceUsername = row[@"username"];
    meta.sourceUserPK = row[@"userPK"];
    meta.sourceFullName = row[@"fullName"];
    meta.sourceMediaCode = row[@"mediaCode"];
    meta.sourceMediaPK = SPKRegramMediaPK(row[@"mediaId"]);
    if ([row[@"width"] doubleValue] > 0) {
        meta.pixelWidth = (int32_t)[row[@"width"] doubleValue];
    }
    if ([row[@"height"] doubleValue] > 0) {
        meta.pixelHeight = (int32_t)[row[@"height"] doubleValue];
    }
    if ([row[@"duration"] doubleValue] > 0) {
        meta.durationSeconds = [row[@"duration"] doubleValue];
    }
    meta.importCapturedDate = row[@"date"];
    // The name of the file gives what is missing.
    SPKGalleryApplyImportHeuristicsFromFilename(row[@"basename"], meta);
    return meta;
}

@end
