// TTColorTweak.m  —  TikTok 47.4.0 (decrypted IPA)
// يغيّر لون النكنيم والوصف في فيديوهات التكتوك + أيقونة إعدادات عائمة
// لا يحتاج جيلبريك ولا Substrate (يستخدم ObjC runtime فقط)

#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>

#define K_NICK_ON  @"ttc_nick_on"
#define K_NICK_ALL @"ttc_nick_all"
#define K_NICK_COL @"ttc_nick_col"
#define K_DESC_ON  @"ttc_desc_on"
#define K_DESC_COL @"ttc_desc_col"
#define K_HIDE_BTN @"ttc_hide_btn"

#define DEF_NICK @"#7B4DFF"
#define DEF_DESC @"#6FD3F7"

static NSUserDefaults *D(void) { return NSUserDefaults.standardUserDefaults; }

#pragma mark - Colors

static UIColor *TTHex(NSString *h) {
    h = [h stringByReplacingOccurrencesOfString:@"#" withString:@""];
    unsigned v = 0;
    [[NSScanner scannerWithString:h] scanHexInt:&v];
    return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0
                           green:((v >> 8) & 0xFF) / 255.0
                            blue:(v & 0xFF) / 255.0 alpha:1];
}

static NSString *TTHexString(UIColor *c) {
    CGFloat r = 0, g = 0, b = 0, a = 0, w = 0;
    if (![c getRed:&r green:&g blue:&b alpha:&a]) {
        if ([c getWhite:&w alpha:&a]) { r = g = b = w; }
    }
    return [NSString stringWithFormat:@"#%02X%02X%02X",
            (int)lroundf(r * 255), (int)lroundf(g * 255), (int)lroundf(b * 255)];
}

// الألوان الفعّالة (nil = الميزة مطفأة)
static UIColor *gNick, *gNickAll, *gDesc;

static void TTReload(void) {
    BOOL nickOn = [D() boolForKey:K_NICK_ON];
    BOOL allOn  = [D() boolForKey:K_NICK_ALL];
    BOOL descOn = [D() boolForKey:K_DESC_ON];
    UIColor *nc = TTHex([D() stringForKey:K_NICK_COL] ?: DEF_NICK);
    UIColor *dc = TTHex([D() stringForKey:K_DESC_COL] ?: DEF_DESC);
    gNick    = nickOn ? nc : nil;
    gNickAll = (nickOn && allOn) ? nc : nil;
    gDesc    = descOn ? dc : nil;
}

#pragma mark - Recolor helpers

static NSAttributedString *TTRecolor(NSAttributedString *s, UIColor *c) {
    if (![s isKindOfClass:NSAttributedString.class] || !s.length) return s;
    NSMutableAttributedString *m = [s mutableCopy];
    [m addAttribute:NSForegroundColorAttributeName value:c range:NSMakeRange(0, m.length)];
    return m;
}

static BOOL TTAlreadyColored(NSAttributedString *s, UIColor *c) {
    if (!s.length) return YES;
    __block BOOL ok = YES;
    [s enumerateAttribute:NSForegroundColorAttributeName
                  inRange:NSMakeRange(0, s.length)
                  options:0
               usingBlock:^(id v, NSRange r, BOOL *stop) {
        if (![v isEqual:c]) { ok = NO; *stop = YES; }
    }];
    return ok;
}

static void TTColorizeButton(UIButton *b, UIColor *c) {
    UIControlState states[3] = { UIControlStateNormal, UIControlStateHighlighted, UIControlStateSelected };
    for (int i = 0; i < 3; i++) {
        NSAttributedString *a = [b attributedTitleForState:states[i]];
        if (a.length && !TTAlreadyColored(a, c)) [b setAttributedTitle:TTRecolor(a, c) forState:states[i]];
        [b setTitleColor:c forState:states[i]];
    }
}

static void TTColorizeView(UIView *v, UIColor *c) {
    SEL gA = @selector(attributedText), sA = @selector(setAttributedText:), sT = @selector(setTextColor:);
    if ([v respondsToSelector:gA] && [v respondsToSelector:sA]) {
        NSAttributedString *cur = ((id (*)(id, SEL))objc_msgSend)(v, gA);
        if ([cur isKindOfClass:NSAttributedString.class] && cur.length && !TTAlreadyColored(cur, c)) {
            ((void (*)(id, SEL, id))objc_msgSend)(v, sA, TTRecolor(cur, c));
        }
    }
    if ([v respondsToSelector:sT]) {
        UIColor *cur = [v respondsToSelector:@selector(textColor)]
            ? ((id (*)(id, SEL))objc_msgSend)(v, @selector(textColor)) : nil;
        if (![cur isEqual:c]) ((void (*)(id, SEL, id))objc_msgSend)(v, sT, c);
    }
}

static void TTColorize(UIView *v, UIColor *c) {
    if (!c) return;
    if ([v isKindOfClass:UIButton.class]) TTColorizeButton((UIButton *)v, c);
    else TTColorizeView(v, c);
}

#pragma mark - Hook engine

typedef UIColor *(^TTColorGetter)(void);
static NSMutableDictionary<NSString *, TTColorGetter> *gTargets;

static void TTHookVoid(Class cls, SEL sel, void (^post)(UIView *)) {
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return;
    IMP orig = method_getImplementation(m);
    IMP n = imp_implementationWithBlock(^(UIView *s) {
        ((void (*)(id, SEL))orig)(s, sel);
        post(s);
    });
    if (!class_addMethod(cls, sel, n, method_getTypeEncoding(m))) method_setImplementation(m, n);
}

static void TTHookObj(Class cls, SEL sel, id (^xf)(UIView *, id)) {
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return;
    IMP orig = method_getImplementation(m);
    IMP n = imp_implementationWithBlock(^(UIView *s, id a) {
        ((void (*)(id, SEL, id))orig)(s, sel, xf(s, a));
    });
    if (!class_addMethod(cls, sel, n, method_getTypeEncoding(m))) method_setImplementation(m, n);
}

static void TTInstallTarget(NSString *name, TTColorGetter getter) {
    Class cls = NSClassFromString(name);
    if (!cls || gTargets[name]) return;
    gTargets[name] = [getter copy];
    void (^post)(UIView *) = ^(UIView *v) {
        UIColor *c = getter();
        if (c) TTColorize(v, c);
    };
    TTHookVoid(cls, @selector(didMoveToWindow), post);
    TTHookVoid(cls, @selector(layoutSubviews), post);
    if (![cls isSubclassOfClass:UIButton.class]) {
        TTHookObj(cls, @selector(setAttributedText:), ^id(UIView *v, id a) {
            UIColor *c = getter();
            return (c && a) ? TTRecolor(a, c) : a;
        });
        TTHookObj(cls, @selector(setTextColor:), ^id(UIView *v, id a) {
            UIColor *c = getter();
            return c ?: a;
        });
    }
}

static void TTInstallAll(void) {
    // النكنيم أسفل الفيديو
    TTInstallTarget(@"AWEPlayInteractionAuthorUserNameButton", ^UIColor *{ return gNick; });
    // "تطبيق على كل النكنيمز" (التعليقات وغيرها)
    TTInstallTarget(@"AWEUserNameLabel", ^UIColor *{ return gNickAll; });
    // وصف الفيديو
    TTInstallTarget(@"AWEPlayInteractionDescriptionLabel", ^UIColor *{ return gDesc; });
}

static UIColor *TTColorForView(UIView *v) {
    for (Class c = v.class; c; c = class_getSuperclass(c)) {
        TTColorGetter g = gTargets[NSStringFromClass(c)];
        if (g) return g();
    }
    return nil;
}

static void TTRefreshView(UIView *v) {
    UIColor *c = TTColorForView(v);
    if (c) { TTColorize(v, c); [v setNeedsLayout]; }
    for (UIView *s in v.subviews) TTRefreshView(s);
}

static NSArray<UIWindow *> *TTWindows(void) {
    NSMutableArray *r = [NSMutableArray array];
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if ([s isKindOfClass:UIWindowScene.class]) [r addObjectsFromArray:((UIWindowScene *)s).windows];
    }
    return r;
}

static void TTRefreshAll(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        for (UIWindow *w in TTWindows()) TTRefreshView(w);
    });
}

#pragma mark - Settings UI

static UIView *TTCard(NSString *title, NSString *sub, UIView *control) {
    UIView *card = [UIView new];
    card.backgroundColor = [UIColor colorWithWhite:0.17 alpha:1];
    card.layer.cornerRadius = 12;
    UILabel *t = [UILabel new];
    t.text = title; t.numberOfLines = 0; t.textColor = UIColor.whiteColor;
    t.font = [UIFont boldSystemFontOfSize:16];
    UILabel *s = [UILabel new];
    s.text = sub; s.numberOfLines = 0; s.textColor = [UIColor colorWithWhite:0.6 alpha:1];
    s.font = [UIFont systemFontOfSize:12];
    UIStackView *txt = [[UIStackView alloc] initWithArrangedSubviews:@[t, s]];
    txt.axis = UILayoutConstraintAxisVertical; txt.spacing = 2;
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[txt, control]];
    row.axis = UILayoutConstraintAxisHorizontal; row.alignment = UIStackViewAlignmentCenter; row.spacing = 12;
    row.layoutMargins = UIEdgeInsetsMake(12, 14, 12, 14);
    row.layoutMarginsRelativeArrangement = YES;
    row.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:row];
    [NSLayoutConstraint activateConstraints:@[
        [row.topAnchor constraintEqualToAnchor:card.topAnchor],
        [row.bottomAnchor constraintEqualToAnchor:card.bottomAnchor],
        [row.leadingAnchor constraintEqualToAnchor:card.leadingAnchor],
        [row.trailingAnchor constraintEqualToAnchor:card.trailingAnchor]]];
    [control setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [control setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    return card;
}

static UISwitch *TTSwitch(NSString *key, void (^extra)(void)) {
    UISwitch *sw = [UISwitch new];
    sw.on = [D() boolForKey:key];
    __weak UISwitch *ws = sw;
    [sw addAction:[UIAction actionWithHandler:^(UIAction *a) {
        [D() setBool:ws.on forKey:key];
        TTReload();
        if (extra) extra();
        TTRefreshAll();
    }] forControlEvents:UIControlEventValueChanged];
    return sw;
}

static UIColorWell *TTWell(NSString *key, NSString *def) {
    UIColorWell *w = [UIColorWell new];
    w.supportsAlpha = NO;
    w.selectedColor = TTHex([D() stringForKey:key] ?: def);
    __weak UIColorWell *ww = w;
    [w addAction:[UIAction actionWithHandler:^(UIAction *a) {
        if (!ww.selectedColor) return;
        [D() setObject:TTHexString(ww.selectedColor) forKey:key];
        TTReload();
        TTRefreshAll();
    }] forControlEvents:UIControlEventValueChanged];
    return w;
}

static UIView *TTPair(UIView *a, UIView *b) {
    UIStackView *s = [[UIStackView alloc] initWithArrangedSubviews:@[a, b]];
    s.axis = UILayoutConstraintAxisHorizontal; s.spacing = 12; s.alignment = UIStackViewAlignmentCenter;
    return s;
}

static void TTEnsureUI(void);

@interface TTSettingsVC : UIViewController
@end

@implementation TTSettingsVC
- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.view.backgroundColor = [UIColor colorWithWhite:0.1 alpha:1];

    UILabel *title = [UILabel new];
    title.text = @"TT Colors — إعدادات الألوان";
    title.textColor = UIColor.whiteColor;
    title.font = [UIFont boldSystemFontOfSize:20];
    title.textAlignment = NSTextAlignmentCenter;
    title.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:title];

    UIScrollView *sc = [UIScrollView new];
    sc.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:sc];

    UIStackView *st = [UIStackView new];
    st.axis = UILayoutConstraintAxisVertical; st.spacing = 12;
    st.translatesAutoresizingMaskIntoConstraints = NO;
    [sc addSubview:st];

    UILayoutGuide *sa = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [title.topAnchor constraintEqualToAnchor:sa.topAnchor constant:16],
        [title.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16],
        [title.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
        [sc.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:12],
        [sc.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [sc.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [sc.bottomAnchor constraintEqualToAnchor:sa.bottomAnchor],
        [st.topAnchor constraintEqualToAnchor:sc.contentLayoutGuide.topAnchor constant:4],
        [st.bottomAnchor constraintEqualToAnchor:sc.contentLayoutGuide.bottomAnchor constant:-20],
        [st.leadingAnchor constraintEqualToAnchor:sc.frameLayoutGuide.leadingAnchor constant:16],
        [st.trailingAnchor constraintEqualToAnchor:sc.frameLayoutGuide.trailingAnchor constant:-16]]];

    [st addArrangedSubview:TTCard(@"تغيير لون النكنيم",
                                  @"يغيّر لون اسم الحساب أسفل الفيديو",
                                  TTPair(TTWell(K_NICK_COL, DEF_NICK), TTSwitch(K_NICK_ON, nil)))];
    [st addArrangedSubview:TTCard(@"تطبيق على كل النكنيمز",
                                  @"يغيّر لون الأسماء في بقية التطبيق (تعليقات…)",
                                  TTSwitch(K_NICK_ALL, nil))];
    [st addArrangedSubview:TTCard(@"تغيير لون الوصف",
                                  @"يغيّر لون وصف الفيديو",
                                  TTPair(TTWell(K_DESC_COL, DEF_DESC), TTSwitch(K_DESC_ON, nil)))];
    [st addArrangedSubview:TTCard(@"إخفاء الأيقونة العائمة",
                                  @"لإظهار الإعدادات لاحقاً: اضغط بثلاث أصابع مطوّلاً على الشاشة",
                                  TTSwitch(K_HIDE_BTN, ^{ TTEnsureUI(); }))];

    UIButton *reset = [UIButton buttonWithType:UIButtonTypeSystem];
    [reset setTitle:@"إعادة الضبط" forState:UIControlStateNormal];
    [reset setTitleColor:UIColor.systemRedColor forState:UIControlStateNormal];
    [reset addAction:[UIAction actionWithHandler:^(UIAction *a) {
        for (NSString *k in @[K_NICK_ON, K_NICK_ALL, K_NICK_COL, K_DESC_ON, K_DESC_COL, K_HIDE_BTN])
            [D() removeObjectForKey:k];
        TTReload(); TTEnsureUI();
        [self dismissViewControllerAnimated:YES completion:nil];
    }] forControlEvents:UIControlEventTouchUpInside];
    [st addArrangedSubview:reset];

    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    [close setTitle:@"إغلاق" forState:UIControlStateNormal];
    close.titleLabel.font = [UIFont boldSystemFontOfSize:17];
    [close addAction:[UIAction actionWithHandler:^(UIAction *a) {
        [self dismissViewControllerAnimated:YES completion:nil];
    }] forControlEvents:UIControlEventTouchUpInside];
    [st addArrangedSubview:close];

    UILabel *note = [UILabel new];
    note.text = @"ملاحظة: عند إطفاء الميزة يعود اللون الأصلي بعد الانتقال لفيديو آخر.";
    note.numberOfLines = 0; note.font = [UIFont systemFontOfSize:11];
    note.textColor = [UIColor colorWithWhite:0.5 alpha:1];
    [st addArrangedSubview:note];
}
@end

#pragma mark - Floating button

static UIButton *gBtn;
static BOOL gTimerStarted;
static char kGestKey;

@interface TTHelper : NSObject
+ (void)openSettings;
+ (void)pan:(UIPanGestureRecognizer *)g;
+ (void)longPress:(UILongPressGestureRecognizer *)g;
@end

@implementation TTHelper
+ (void)openSettings {
    UIWindow *w = nil;
    for (UIWindow *x in TTWindows()) if (x.isKeyWindow) { w = x; break; }
    UIViewController *vc = w.rootViewController;
    while (vc.presentedViewController) {
        if ([vc.presentedViewController isKindOfClass:TTSettingsVC.class]) return;
        vc = vc.presentedViewController;
    }
    if (!vc) return;
    TTSettingsVC *s = [TTSettingsVC new];
    s.modalPresentationStyle = UIModalPresentationPageSheet;
    if (@available(iOS 15.0, *)) {
        s.sheetPresentationController.detents = @[UISheetPresentationControllerDetent.mediumDetent,
                                                  UISheetPresentationControllerDetent.largeDetent];
    }
    [vc presentViewController:s animated:YES completion:nil];
}
+ (void)pan:(UIPanGestureRecognizer *)g {
    UIView *v = g.view; UIView *sv = v.superview; if (!sv) return;
    CGPoint t = [g translationInView:sv];
    CGPoint c = CGPointMake(v.center.x + t.x, v.center.y + t.y);
    c.x = MAX(25, MIN(sv.bounds.size.width - 25, c.x));
    c.y = MAX(60, MIN(sv.bounds.size.height - 60, c.y));
    v.center = c;
    [g setTranslation:CGPointZero inView:sv];
}
+ (void)longPress:(UILongPressGestureRecognizer *)g {
    if (g.state == UIGestureRecognizerStateBegan) [self openSettings];
}
@end

static void TTEnsureUI(void) {
    UIWindow *w = nil;
    for (UIWindow *x in TTWindows()) if (x.isKeyWindow) { w = x; break; }
    if (!w) return;

    if (!gBtn) {
        gBtn = [UIButton buttonWithType:UIButtonTypeCustom];
        gBtn.frame = CGRectMake(w.bounds.size.width - 52, 130, 40, 40);
        gBtn.backgroundColor = [UIColor colorWithWhite:0 alpha:0.45];
        gBtn.layer.cornerRadius = 20;
        gBtn.tintColor = UIColor.whiteColor;
        UIImage *img = [UIImage systemImageNamed:@"paintbrush.fill"];
        if (img) [gBtn setImage:img forState:UIControlStateNormal];
        else [gBtn setTitle:@"🎨" forState:UIControlStateNormal];
        [gBtn addTarget:TTHelper.class action:@selector(openSettings) forControlEvents:UIControlEventTouchUpInside];
        [gBtn addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:TTHelper.class action:@selector(pan:)]];
    }
    gBtn.hidden = [D() boolForKey:K_HIDE_BTN];
    if (gBtn.superview != w) [w addSubview:gBtn];
    [w bringSubviewToFront:gBtn];

    if (!objc_getAssociatedObject(w, &kGestKey)) {
        UILongPressGestureRecognizer *lp =
            [[UILongPressGestureRecognizer alloc] initWithTarget:TTHelper.class action:@selector(longPress:)];
        lp.numberOfTouchesRequired = 3;
        lp.minimumPressDuration = 1.0;
        lp.cancelsTouchesInView = NO;
        [w addGestureRecognizer:lp];
        objc_setAssociatedObject(w, &kGestKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

#pragma mark - Entry

__attribute__((constructor))
static void TTInit(void) {
    @autoreleasepool {
        gTargets = [NSMutableDictionary dictionary];
        TTReload();
        TTInstallAll();
        NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
        void (^go)(NSNotification *) = ^(NSNotification *n) {
            TTInstallAll();
            if (!gTimerStarted) {
                gTimerStarted = YES;
                [NSTimer scheduledTimerWithTimeInterval:2.0 repeats:YES block:^(NSTimer *t) {
                    TTInstallAll();
                    TTEnsureUI();
                }];
            }
            TTEnsureUI();
        };
        [nc addObserverForName:UIApplicationDidFinishLaunchingNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:go];
        [nc addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:go];
    }
}
