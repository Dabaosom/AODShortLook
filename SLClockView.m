#import "SLClockView.h"
#import "SLCommon.h"

@interface SLClockView ()
@property (nonatomic, strong) UIView *blackout;
@property (nonatomic, strong) UILabel *timeLabel;
@property (nonatomic, strong) UILabel *dateLabel;
@property (nonatomic, strong) UIView *chipRow;
@property (nonatomic, strong) NSTimer *clockTimer;
@property (nonatomic, strong) NSTimer *shiftTimer;
@property (nonatomic, strong) NSDateFormatter *tf;
@property (nonatomic, strong) NSDateFormatter *df;
@end

@implementation SLClockView

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor clearColor];

        // 纯黑底：OLED 上这部分像素完全熄灭，是省电的关键
        _blackout = [[UIView alloc] initWithFrame:self.bounds];
        _blackout.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _blackout.backgroundColor = [UIColor blackColor];
        [self addSubview:_blackout];

        CGFloat w = frame.size.width ?: [UIScreen mainScreen].bounds.size.width;
        CGFloat h = frame.size.height ?: [UIScreen mainScreen].bounds.size.height;

        _timeLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, h * 0.18, w, 96)];
        _timeLabel.textAlignment = NSTextAlignmentCenter;
        _timeLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.55];  // 不要纯白，压亮度
        _timeLabel.font = [UIFont fontWithName:@"HelveticaNeue-UltraLight" size:88]
                       ?: [UIFont systemFontOfSize:88 weight:UIFontWeightUltraLight];
        _timeLabel.adjustsFontSizeToFitWidth = YES;
        [self addSubview:_timeLabel];

        _dateLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, h * 0.18 + 96, w, 24)];
        _dateLabel.textAlignment = NSTextAlignmentCenter;
        _dateLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.38];
        _dateLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightRegular];
        [self addSubview:_dateLabel];

        _chipRow = [[UIView alloc] initWithFrame:CGRectMake(0, h * 0.18 + 140, w, 56)];
        [self addSubview:_chipRow];

        _tf = [NSDateFormatter new];
        _tf.dateFormat = @"HH:mm";
        _df = [NSDateFormatter new];
        _df.dateFormat = @"M月d日 EEEE";
        _df.locale = [NSLocale localeWithLocaleIdentifier:@"zh_CN"];

        [self tick];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    self.blackout.frame = self.bounds;
    self.timeLabel.frame = CGRectMake(0, h * 0.18, w, 96);
    self.dateLabel.frame = CGRectMake(0, h * 0.18 + 96, w, 24);
    self.chipRow.frame = CGRectMake(0, h * 0.18 + 140, w, 56);
    [self layoutChips];
}

- (void)layoutChips {
    CGFloat d = [SLPrefs chipDiameter];
    CGFloat gap = 12, total = self.chipRow.subviews.count * d + (self.chipRow.subviews.count - 1) * gap;
    CGFloat x = (self.chipRow.bounds.size.width - total) / 2.0;
    for (UIView *c in self.chipRow.subviews) {
        c.frame = CGRectMake(x, (self.chipRow.bounds.size.height - d) / 2.0, d, d);
        c.layer.cornerRadius = d / 2.0;
        x += d + gap;
    }
}

#pragma mark - 计时

- (void)start {
    if (self.clockTimer) return;
    self.clockTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *t){ [self tick]; }];
    if ([SLPrefs pixelShift]) {
        self.shiftTimer = [NSTimer scheduledTimerWithTimeInterval:60.0 repeats:YES block:^(NSTimer *t){
            [self shift];
        }];
    }
}

- (void)stop {
    [self.clockTimer invalidate]; self.clockTimer = nil;
    [self.shiftTimer invalidate]; self.shiftTimer = nil;
}

- (void)tick {
    NSDate *now = [NSDate date];
    self.timeLabel.text = [self.tf stringFromDate:now];
    self.dateLabel.text = [self.df stringFromDate:now];
}

// 防烧屏：每分钟整体平移 1~2px，位置来自确定的伪随机序列，避免长时间同一像素受压
- (void)shift {
    static int seq[] = {0, 1, 2, 1, 0, -1, -2, -1};
    static int i = 0;
    CGFloat dx = seq[i % 8], dy = seq[(i / 2 + 3) % 8];
    i++;
    self.timeLabel.transform = CGAffineTransformMakeTranslation(dx, dy);
    self.dateLabel.transform = CGAffineTransformMakeTranslation(dx * 0.5, dy * 0.5);
}

#pragma mark - 头像

- (void)addChip:(UIView *)chip {
    [self.chipRow addSubview:chip];
    [self layoutChips];
}

- (void)removeChip:(UIView *)chip {
    [chip removeFromSuperview];
    [self layoutChips];
}

@end
