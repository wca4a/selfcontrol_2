#import "SCScheduleWindowController.h"
#import "SCXPCClient.h"
#import "SCWeeklySchedule.h"

@interface SCScheduleWindowController () <NSTextViewDelegate, NSWindowDelegate>
@property SCXPCClient *client;
@property NSButton *enabledButton;
@property NSArray<NSButton *> *dayButtons;
@property NSDatePicker *startPicker;
@property NSDatePicker *endPicker;
@property NSPopUpButton *zonePicker;
@property NSTextView *sitesView;
@property NSTextField *statusLabel;
@property NSTextField *messageLabel;
@property NSButton *saveButton;
@property NSButton *reloadButton;
@property NSButton *installButton;
@property NSArray<NSControl *> *editingControls;
@property NSDictionary *savedStatus;
@property NSTimer *refreshTimer;
@property BOOL dirty;
@property BOOL busy;
@property BOOL reading;
@property BOOL available;
@property BOOL preview;
@end

@implementation SCScheduleWindowController

- (instancetype)initWithClient:(SCXPCClient *)client {
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,640,760)
        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable
        backing:NSBackingStoreBuffered defer:NO];
    if ((self = [super initWithWindow:window])) {
        self.client = client;
        self.preview = [NSProcessInfo.processInfo.environment[@"SC_SCHEDULE_PREVIEW"] boolValue];
        window.title = @"SelfControl Schedule";
        window.delegate = self;
        window.releasedWhenClosed = NO;
        [self buildInterface];
        [self populate:SCWeeklySchedule.defaultConfiguration];
        [window center];
    }
    return self;
}

- (NSTextField *)label:(NSString *)text bold:(BOOL)bold {
    NSTextField *label = [NSTextField wrappingLabelWithString:text];
    label.font = bold ? [NSFont boldSystemFontOfSize:13] : [NSFont systemFontOfSize:13];
    return label;
}
- (NSStackView *)row:(NSArray<NSView *> *)views {
    NSStackView *row = [NSStackView stackViewWithViews:views];
    row.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    row.alignment = NSLayoutAttributeCenterY;
    row.spacing = 12;
    return row;
}
- (NSDatePicker *)timePicker:(NSString *)label {
    NSDatePicker *picker = [NSDatePicker new];
    picker.datePickerStyle = NSTextFieldAndStepperDatePickerStyle;
    picker.datePickerElements = NSHourMinuteDatePickerElementFlag;
    picker.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
    picker.target = self;
    picker.action = @selector(changed:);
    [picker setAccessibilityLabel:label];
    return picker;
}
- (void)buildInterface {
    NSView *content = self.window.contentView;
    self.statusLabel = [self label:@"Connecting to the background service…" bold:YES];
    [self.statusLabel setAccessibilityIdentifier:@"schedule-status"];
    self.enabledButton = [NSButton checkboxWithTitle:@"Enable recurring blocks" target:self action:@selector(changed:)];
    NSMutableArray *days = [NSMutableArray array];
    NSArray *names = @[@"Mon",@"Tue",@"Wed",@"Thu",@"Fri",@"Sat",@"Sun"];
    NSArray *numbers = @[@2,@3,@4,@5,@6,@7,@1];
    for (NSInteger index = 0; index < 7; index++) {
        NSButton *button = [NSButton checkboxWithTitle:names[index] target:self action:@selector(changed:)];
        button.tag = [numbers[index] integerValue];
        [days addObject:button];
    }
    self.dayButtons = days;
    self.startPicker = [self timePicker:@"Block start time"];
    self.endPicker = [self timePicker:@"Block end time"];
    self.zonePicker = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    [self.zonePicker addItemsWithTitles:[NSTimeZone.knownTimeZoneNames sortedArrayUsingSelector:@selector(compare:)]];
    self.zonePicker.target = self;
    self.zonePicker.action = @selector(changed:);
    [self.zonePicker setAccessibilityLabel:@"Schedule time zone"];

    self.sitesView = [[NSTextView alloc] initWithFrame:NSMakeRect(0,0,556,160)];
    self.sitesView.richText = NO;
    self.sitesView.font = [NSFont systemFontOfSize:13];
    self.sitesView.automaticQuoteSubstitutionEnabled = NO;
    self.sitesView.automaticDashSubstitutionEnabled = NO;
    self.sitesView.automaticSpellingCorrectionEnabled = NO;
    self.sitesView.textContainerInset = NSMakeSize(8,8);
    self.sitesView.delegate = self;
    [self.sitesView setAccessibilityLabel:@"Blocked website domains, one per line"];
    NSScrollView *scroll = [NSScrollView new];
    scroll.borderType = NSBezelBorder;
    scroll.hasVerticalScroller = YES;
    scroll.documentView = self.sitesView;
    self.sitesView.verticallyResizable = YES;
    self.sitesView.horizontallyResizable = NO;
    self.sitesView.autoresizingMask = NSViewWidthSizable;
    self.sitesView.textContainer.widthTracksTextView = YES;
    [scroll.heightAnchor constraintEqualToConstant:170].active = YES;

    NSTextField *explanation = [self label:@"During blocked hours, the sites, schedule, and enable switch are locked. You can edit them again when the block ends. Closing this app does not stop the schedule." bold:NO];
    explanation.textColor = NSColor.secondaryLabelColor;
    NSTextField *overnight = [self label:@"An end time earlier than the start continues into the next day. The selected days are the days each block starts. Times stay in the zone below." bold:NO];
    overnight.textColor = NSColor.secondaryLabelColor;
    self.messageLabel = [self label:@"" bold:NO];
    [self.messageLabel.heightAnchor constraintGreaterThanOrEqualToConstant:34].active = YES;
    self.saveButton = [NSButton buttonWithTitle:@"Save Schedule" target:self action:@selector(saveSchedule:)];
    self.saveButton.keyEquivalent = @"\r";
    self.reloadButton = [NSButton buttonWithTitle:@"Reload" target:self action:@selector(reloadClicked:)];
    self.installButton = [NSButton buttonWithTitle:@"Install Background Service…" target:self action:@selector(installService:)];
    self.installButton.hidden = YES;
    NSView *spacer = [NSView new];
    [spacer setContentHuggingPriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    NSStackView *footer = [self row:@[self.installButton,spacer,self.reloadButton,self.saveButton]];

    NSStackView *stack = [NSStackView stackViewWithViews:@[
        self.statusLabel, explanation, self.enabledButton,
        [self label:@"Repeat on" bold:YES], [self row:days],
        [self row:@[[self label:@"From" bold:NO],self.startPicker,[self label:@"until" bold:NO],self.endPicker]],
        overnight, [self row:@[[self label:@"Time zone" bold:NO],self.zonePicker]],
        [self label:@"Websites · one domain per line, such as youtube.com" bold:YES],scroll,self.messageLabel,footer]];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.alignment = NSLayoutAttributeLeading;
    stack.spacing = 12;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [content addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:28],
        [stack.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-28],
        [stack.topAnchor constraintEqualToAnchor:content.topAnchor constant:24],
        [stack.bottomAnchor constraintLessThanOrEqualToAnchor:content.bottomAnchor constant:-20],
        [explanation.widthAnchor constraintEqualToAnchor:stack.widthAnchor],
        [overnight.widthAnchor constraintEqualToAnchor:stack.widthAnchor],
        [self.statusLabel.widthAnchor constraintEqualToAnchor:stack.widthAnchor],
        [self.messageLabel.widthAnchor constraintEqualToAnchor:stack.widthAnchor],
        [scroll.widthAnchor constraintEqualToAnchor:stack.widthAnchor],
        [footer.widthAnchor constraintEqualToAnchor:stack.widthAnchor]]];
    self.editingControls = [@[self.enabledButton,self.startPicker,self.endPicker,self.zonePicker] arrayByAddingObjectsFromArray:days];
    [self updateLockState];
}

- (void)showWindow:(id)sender {
    [super showWindow:sender];
    [self reloadSchedule];
    if (!self.refreshTimer) {
        __weak typeof(self) weakSelf = self;
        self.refreshTimer = [NSTimer timerWithTimeInterval:1 repeats:YES block:^(NSTimer *timer) { [weakSelf reloadSchedule]; }];
        [NSRunLoop.mainRunLoop addTimer:self.refreshTimer forMode:NSRunLoopCommonModes];
    }
}
- (void)windowWillClose:(NSNotification *)notification {
    [self.refreshTimer invalidate]; self.refreshTimer = nil;
}
- (void)populate:(NSDictionary *)configuration {
    self.enabledButton.state = [configuration[@"Enabled"] boolValue] ? NSControlStateValueOn : NSControlStateValueOff;
    for (NSButton *day in self.dayButtons) day.state = [configuration[@"Weekdays"] containsObject:@(day.tag)] ? NSControlStateValueOn : NSControlStateValueOff;
    self.startPicker.dateValue = [NSDate dateWithTimeIntervalSince1970:[configuration[@"StartMinute"] integerValue] * 60];
    self.endPicker.dateValue = [NSDate dateWithTimeIntervalSince1970:[configuration[@"EndMinute"] integerValue] * 60];
    [self.zonePicker selectItemWithTitle:configuration[@"TimeZoneID"]];
    self.sitesView.string = [configuration[@"Blocklist"] componentsJoinedByString:@"\n"];
}
- (NSString *)displayDate:(NSDate *)date {
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.dateStyle = NSDateFormatterMediumStyle;
    formatter.timeStyle = NSDateFormatterShortStyle;
    formatter.timeZone = [NSTimeZone timeZoneWithName:self.savedStatus[@"Configuration"][@"TimeZoneID"]];
    return [NSString stringWithFormat:@"%@ (%@)", [formatter stringFromDate:date], formatter.timeZone.name];
}
- (void)updateLockState {
    BOOL locked = [self.savedStatus[@"Locked"] boolValue];
    BOOL editable = self.available && !self.busy && !locked;
    for (NSControl *control in self.editingControls) control.enabled = editable;
    self.sitesView.editable = editable;
    self.saveButton.enabled = editable && self.dirty;
    self.reloadButton.enabled = !self.busy && !self.reading;
    self.installButton.enabled = !self.busy;
    if (self.busy) self.statusLabel.stringValue = @"Saving settings…";
    else if (!self.available) self.statusLabel.stringValue = @"Background service is not connected";
    else if (locked) self.statusLabel.stringValue = [NSString stringWithFormat:@"Locked until %@", [self displayDate:self.savedStatus[@"LockedUntil"]]];
    else if ([self.savedStatus[@"Configuration"][@"Enabled"] boolValue] && self.savedStatus[@"NextStart"])
        self.statusLabel.stringValue = [NSString stringWithFormat:@"Scheduled · next block %@", [self displayDate:self.savedStatus[@"NextStart"]]];
    else self.statusLabel.stringValue = @"Schedule is off · settings are editable";
}
- (void)applyStatus:(NSDictionary *)status {
    BOOL newlyLocked = [status[@"Locked"] boolValue] && ![self.savedStatus[@"Locked"] boolValue];
    self.savedStatus = status;
    self.available = YES;
    self.installButton.hidden = YES;
    if (!self.dirty || newlyLocked) { [self populate:status[@"Configuration"]]; self.dirty = NO; }
    if ([status[@"Error"] length]) self.messageLabel.stringValue = [NSString stringWithFormat:@"Blocking needs attention: %@",status[@"Error"]];
    [self updateLockState];
}
- (void)reloadSchedule {
    if (self.reading || self.busy) return;
    if (self.preview) {
        NSMutableDictionary *configuration = [SCWeeklySchedule.defaultConfiguration mutableCopy];
        configuration[@"Blocklist"] = @[@"youtube.com",@"reddit.com",@"x.com"];
        [self applyStatus:@{@"Configuration":configuration,@"Locked":@NO,@"Error":@""}];
        self.messageLabel.stringValue = @"Interface preview. No blocking service is installed or changed.";
        return;
    }
    self.reading = YES;
    [self.client getSchedule:^(NSDictionary *status, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            self.reading = NO;
            if (error) {
                self.available = NO;
                self.installButton.hidden = NO;
                self.messageLabel.stringValue = @"Install the background service once to enable scheduling. macOS will ask for administrator authorization.";
                [self updateLockState];
            } else [self applyStatus:status];
        });
    }];
}
- (void)changed:(id)sender { self.dirty = YES; self.messageLabel.stringValue = @"Unsaved changes. Saving during blocked hours starts and locks the block immediately."; [self updateLockState]; }
- (void)textDidChange:(NSNotification *)notification { [self changed:notification.object]; }
- (void)reloadClicked:(id)sender { self.dirty = NO; self.messageLabel.stringValue = @""; [self reloadSchedule]; }
- (NSDictionary *)draft {
    NSMutableArray *days = [NSMutableArray array], *sites = [NSMutableArray array];
    for (NSButton *day in self.dayButtons) if (day.state == NSControlStateValueOn) [days addObject:@(day.tag)];
    for (NSString *line in [self.sitesView.string componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
        NSString *site = [[line stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet] lowercaseString];
        if ([site hasPrefix:@"https://"] || [site hasPrefix:@"http://"]) site = [NSURL URLWithString:site].host ?: site;
        if (site.length) [sites addObject:site];
    }
    NSCalendar *calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    calendar.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
    NSInteger (^minutes)(NSDate *) = ^NSInteger(NSDate *date) { return [calendar component:NSCalendarUnitHour fromDate:date] * 60 + [calendar component:NSCalendarUnitMinute fromDate:date]; };
    return @{@"Enabled":@(self.enabledButton.state == NSControlStateValueOn),@"Weekdays":days,
        @"StartMinute":@(minutes(self.startPicker.dateValue)),@"EndMinute":@(minutes(self.endPicker.dateValue)),
        @"TimeZoneID":self.zonePicker.titleOfSelectedItem ?: NSTimeZone.localTimeZone.name,@"Blocklist":sites};
}
- (void)saveSchedule:(id)sender {
    if (self.busy || !self.available || [self.savedStatus[@"Locked"] boolValue]) return;
    NSError *error;
    NSDictionary *draft = [SCWeeklySchedule validatedConfiguration:[self draft] error:&error];
    if (!draft) { self.messageLabel.stringValue = error.localizedDescription; return; }
    if (self.preview) { self.dirty = NO; [self applyStatus:@{@"Configuration":draft,@"Locked":@NO,@"Error":@""}]; return; }
    self.busy = YES; [self updateLockState];
    [self.client setSchedule:draft reply:^(NSError *saveError) {
        dispatch_async(dispatch_get_main_queue(), ^{
            self.busy = NO;
            if (!saveError) self.dirty = NO;
            self.messageLabel.stringValue = saveError ? saveError.localizedDescription : @"Schedule saved. It runs even when this app is closed.";
            [self updateLockState]; [self reloadSchedule];
        });
    }];
}
- (void)installService:(id)sender {
    if (self.busy) return;
    self.busy = YES; [self updateLockState]; self.statusLabel.stringValue = @"Installing background service…";
    [self.client installDaemon:^(NSError *error) {
        self.busy = NO;
        if (error) { self.messageLabel.stringValue = error.localizedDescription; [self updateLockState]; }
        else [self.client refreshConnectionAndRun:^{ [self reloadSchedule]; }];
    }];
}
@end
