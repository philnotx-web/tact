#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#include "VirtualDisplay.h"

// Private CoreGraphics classes, declared as screen-sharing tools declare them.
// They are looked up at run time, so nothing links against private symbols.

@interface CGVirtualDisplayDescriptor : NSObject
@property (retain, nonatomic) dispatch_queue_t queue;
@property (retain, nonatomic) NSString *name;
@property (nonatomic) unsigned int maxPixelsHigh;
@property (nonatomic) unsigned int maxPixelsWide;
@property (nonatomic) CGSize sizeInMillimeters;
@property (nonatomic) unsigned int serialNum;
@property (nonatomic) unsigned int productID;
@property (nonatomic) unsigned int vendorID;
@end

@interface CGVirtualDisplayMode : NSObject
- (instancetype)initWithWidth:(unsigned int)width height:(unsigned int)height refreshRate:(double)refreshRate;
@end

@interface CGVirtualDisplaySettings : NSObject
@property (retain, nonatomic) NSArray *modes;
@property (nonatomic) unsigned int hiDPI;
@end

@interface CGVirtualDisplay : NSObject
- (instancetype)initWithDescriptor:(CGVirtualDisplayDescriptor *)descriptor;
- (BOOL)applySettings:(CGVirtualDisplaySettings *)settings;
@property (readonly, nonatomic) CGDirectDisplayID displayID;
@end

static CGVirtualDisplay *current = nil;

uint32_t tact_virtual_display_create(const char *name, uint32_t widthPoints, uint32_t heightPoints, double refreshRate, uint32_t serial) {
    Class descriptorClass = NSClassFromString(@"CGVirtualDisplayDescriptor");
    Class displayClass = NSClassFromString(@"CGVirtualDisplay");
    Class settingsClass = NSClassFromString(@"CGVirtualDisplaySettings");
    Class modeClass = NSClassFromString(@"CGVirtualDisplayMode");
    if (!descriptorClass || !displayClass || !settingsClass || !modeClass) return 0;

    unsigned int pixelsWide = widthPoints * 2;
    unsigned int pixelsHigh = heightPoints * 2;

    CGVirtualDisplayDescriptor *descriptor = [[descriptorClass alloc] init];
    descriptor.queue = dispatch_get_main_queue();
    descriptor.name = [NSString stringWithUTF8String:name];
    descriptor.maxPixelsWide = pixelsWide;
    descriptor.maxPixelsHigh = pixelsHigh;
    // About 218 pixels per inch, like a 5K Studio Display, so macOS picks the
    // Retina ("looks like") mode by itself.
    descriptor.sizeInMillimeters = CGSizeMake(pixelsWide / 218.0 * 25.4, pixelsHigh / 218.0 * 25.4);
    descriptor.vendorID = 0x7461;   // "ta"
    descriptor.productID = 0x6374;  // "ct"
    descriptor.serialNum = serial;

    CGVirtualDisplay *display = [[displayClass alloc] initWithDescriptor:descriptor];
    if (!display || display.displayID == 0) return 0;

    CGVirtualDisplaySettings *settings = [[settingsClass alloc] init];
    settings.hiDPI = 1;
    settings.modes = @[
        [[modeClass alloc] initWithWidth:pixelsWide height:pixelsHigh refreshRate:refreshRate],
        [[modeClass alloc] initWithWidth:widthPoints height:heightPoints refreshRate:refreshRate],
    ];
    if (![display applySettings:settings]) return 0;

    current = display;
    return display.displayID;
}

void tact_virtual_display_destroy(void) {
    current = nil;
}
