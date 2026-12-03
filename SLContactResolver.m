#import "SLContactResolver.h"
#import "SLCommon.h"
#import <objc/runtime.h>
#import <objc/message.h>
#import <dlfcn.h>
#import <sqlite3.h>

/*
 两条取头像的路：
 A) CNContactStore（Contacts.framework，走 TCC）——SpringBoard 进程一般没有通讯录权限，
    所以必须判 dataAccess 状态，别指望它一定成。
 B) 直读 AddressBook.sqlitedb（越狱环境文件可读）——不走 TCC，最稳。
    路径：/var/mobile/Library/AddressBook/AddressBook.sqlitedb
          （rootless 下若被重定向，先试 /var/jb/... 再回落）
 */
@implementation SLContactResolver

+ (UIImage *)avatarForHandle:(NSString *)handle size:(CGFloat)size {
    if (handle.length == 0) return nil;
    UIImage *img = [self avatarViaContactsFramework:handle];
    if (img) return [self normalize:img size:size];
    img = [self avatarViaSQLite:handle];
    return img ? [self normalize:img size:size] : nil;
}

#pragma mark - A: Contacts.framework

+ (UIImage *)avatarViaContactsFramework:(NSString *)handle {
    static Class storeCls, contactCls, phoneCls;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        dlopen("/System/Library/Frameworks/Contacts.framework/Contacts", RTLD_LAZY);
        storeCls   = NSClassFromString(@"CNContactStore");
        contactCls = NSClassFromString(@"CNContact");
        phoneCls   = NSClassFromString(@"CNPhoneNumber");
    });
    if (!storeCls || !contactCls) return nil;

    BOOL isEmail = [handle containsString:@"@"];
    NSPredicate *pred = nil;
    if (isEmail) {
        SEL s = NSSelectorFromString(@"predicateForContactsMatchingEmailAddress:");
        if (![contactCls respondsToSelector:s]) return nil;
        pred = ((id(*)(id, SEL, id))objc_msgSend)(contactCls, s, handle);
    } else {
        if (!phoneCls) return nil;
        SEL ps = NSSelectorFromString(@"phoneNumberWithStringValue:");
        if (![phoneCls respondsToSelector:ps]) return nil;
        id phone = ((id(*)(id, SEL, id))objc_msgSend)(phoneCls, ps, handle);
        SEL s = NSSelectorFromString(@"predicateForContactsMatchingPhoneNumber:");
        if (![contactCls respondsToSelector:s]) return nil;
        pred = ((id(*)(id, SEL, id))objc_msgSend)(contactCls, s, phone);
    }
    if (!pred) return nil;

    id store = [storeCls new];
    NSArray *keys = @[@"thumbnailImageData", @"imageDataAvailable"];
    NSError *err = nil;
    SEL s = NSSelectorFromString(@"unifiedContactsMatchingPredicate:keysToFetch:error:");
    if (![store respondsToSelector:s]) return nil;
    NSArray *res = ((id(*)(id, SEL, id, id, id*))objc_msgSend)(store, s, pred, keys, &err);
    if (!res.count) return nil;

    id c = res.firstObject;
    NSData *data = [c valueForKey:@"thumbnailImageData"];
    if (!data) data = [c valueForKey:@"imageData"];
    return data ? [UIImage imageWithData:data] : nil;
}

#pragma mark - B: SQLite 直读

+ (UIImage *)avatarViaSQLite:(NSString *)handle {
    static sqlite3 *db = NULL;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        const char *paths[] = {
            "/var/mobile/Library/AddressBook/AddressBook.sqlitedb",
            "/var/jb/var/mobile/Library/AddressBook/AddressBook.sqlitedb",
        };
        for (int i = 0; i < 2; i++) {
            if (sqlite3_open_v2(paths[i], &db, SQLITE_OPEN_READONLY, NULL) == SQLITE_OK) break;
            if (db) { sqlite3_close(db); db = NULL; }
        }
        if (db) sqlite3_busy_timeout(db, 800);
    });
    if (!db) return nil;

    NSString *digits = [[handle componentsSeparatedByCharactersInSet:
                         [[NSCharacterSet decimalDigitCharacterSet] invertedSet]] componentsJoinedByString:@""];
    if (digits.length < 7) return nil;
    NSString *tail = [digits substringFromIndex:digits.length - 7];

    // ABMultiValue.value 存的是原始号码，直接按后 7 位模糊匹配
    const char *sql =
        "SELECT p.thumbnailData, p.imageData FROM ABPerson p "
        "JOIN ABMultiValue m ON m.record_id = p.ROWID "
        "WHERE m.value LIKE ? LIMIT 1;";
    sqlite3_stmt *st = NULL;
    if (sqlite3_prepare_v2(db, sql, -1, &st, NULL) != SQLITE_OK) return nil;
    NSString *like = [NSString stringWithFormat:@"%%%@%%", tail];
    sqlite3_bind_text(st, 1, like.UTF8String, -1, SQLITE_TRANSIENT);

    UIImage *img = nil;
    if (sqlite3_step(st) == SQLITE_ROW) {
        const void *bytes = sqlite3_column_blob(st, 0);
        int len = sqlite3_column_bytes(st, 0);
        NSData *d = (bytes && len > 0) ? [NSData dataWithBytes:bytes length:len] : nil;
        if (!d) {
            bytes = sqlite3_column_blob(st, 1);
            len = sqlite3_column_bytes(st, 1);
            if (bytes && len > 0) d = [NSData dataWithBytes:bytes length:len];
        }
        if (d) img = [UIImage imageWithData:d];
    }
    sqlite3_finalize(st);
    return img;
}

#pragma mark - 缩放

+ (UIImage *)normalize:(UIImage *)img size:(CGFloat)size {
    if (!img) return nil;
    CGImageRef src = img.CGImage;
    if (!src) return nil;
    CGFloat w = CGImageGetWidth(src), h = CGImageGetHeight(src);
    CGFloat side = MIN(w, h);
    CGRect crop = CGRectMake((w - side) / 2.0, (h - side) / 2.0, side, side);
    CGImageRef cropped = CGImageCreateWithImageInRect(src, crop);
    if (!cropped) return img;

    UIGraphicsBeginImageContextWithOptions(CGSizeMake(size, size), NO, 1.0);
    [[UIImage imageWithCGImage:cropped] drawInRect:CGRectMake(0, 0, size, size)];
    UIImage *out = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    CGImageRelease(cropped);
    return out;
}

@end
