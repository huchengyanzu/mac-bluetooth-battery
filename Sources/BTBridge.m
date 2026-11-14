#import "BTBridge.h"
#import <IOBluetooth/IOBluetooth.h>
#import <CoreBluetooth/CoreBluetooth.h>

static id SafeValue(NSObject *device, NSString *key) {
    @try {
        return [device valueForKey:key];
    } @catch (NSException *exception) {
        return nil;
    }
}

static NSNumber *NumberValue(id value) {
    return [value isKindOfClass:[NSNumber class]] ? (NSNumber *)value : nil;
}

// Private battery properties may use zero for unknown/unavailable values.
static NSNumber *BatteryValue(id value) {
    NSNumber *number = NumberValue(value);
    double percent = number.doubleValue;
    return number && percent > 0 && percent <= 100 ? number : nil;
}

static NSString *GuessType(NSString *name) {
    NSString *lower = [name lowercaseString];
    if ([lower containsString:@"keyboard"] || [lower containsString:@"键盘"]) return @"keyboard";
    if ([lower containsString:@"mouse"] || [lower containsString:@"鼠标"] ||
        [lower containsString:@"trackpad"]) return @"mouse";
    if ([lower containsString:@"airpods"] || [lower containsString:@"headset"] ||
        [lower containsString:@"headphone"] || [lower containsString:@"耳机"] ||
        [lower containsString:@"buds"]) return @"headset";
    if ([lower containsString:@"speaker"] || [lower containsString:@"音箱"]) return @"speaker";
    if ([lower containsString:@"watch"] || [lower containsString:@"手表"]) return @"watch";
    if ([lower containsString:@"ipad"] || [lower containsString:@"iphone"]) return @"phone";
    return @"other";
}

NSArray<NSDictionary<NSString *, id> *> *BTCollectPairedDevices(void) {
    NSMutableArray *result = [NSMutableArray array];
    @try {
        NSArray *devices = [IOBluetoothDevice pairedDevices];
        for (IOBluetoothDevice *device in devices) {
            if (![device isKindOfClass:[IOBluetoothDevice class]]) continue;
            NSString *name = [device nameOrAddress] ?: @"未知设备";
            NSString *address = [device addressString] ?: name;

            NSMutableDictionary *item = [NSMutableDictionary dictionary];
            item[@"name"] = name;
            item[@"id"] = address;
            item[@"connected"] = @([device isConnected]);
            item[@"type"] = GuessType(name);
            item[@"source"] = @"iobluetooth";

            NSNumber *single = BatteryValue(SafeValue(device, @"batteryPercentSingle"));
            NSNumber *combined = BatteryValue(SafeValue(device, @"batteryPercentCombined"));
            NSNumber *headset = BatteryValue(SafeValue(device, @"headsetBatteryPercent"));
            NSNumber *left = BatteryValue(SafeValue(device, @"batteryPercentLeft"));
            NSNumber *right = BatteryValue(SafeValue(device, @"batteryPercentRight"));
            NSNumber *caseLevel = BatteryValue(SafeValue(device, @"batteryPercentCase"));

            // Unlike an NSArray literal, a C array can safely contain nil.
            NSNumber *candidates[] = {single, combined, headset};
            NSNumber *primary = nil;
            for (NSUInteger index = 0; index < 3; index++) {
                if (candidates[index]) { primary = candidates[index]; break; }
            }
            if (primary) item[@"battery"] = primary;
            if (left && [left intValue] > 0) item[@"left"] = left;
            if (right && [right intValue] > 0) item[@"right"] = right;
            if (caseLevel && [caseLevel intValue] > 0) item[@"case"] = caseLevel;

            NSNumber *lowEnergy = NumberValue(SafeValue(device, @"lowEnergyDevice"));
            item[@"lowEnergy"] = @([lowEnergy boolValue]);

            id peripheralValue = SafeValue(device, @"peripheral");
            if ([peripheralValue isKindOfClass:[CBPeripheral class]]) {
                item[@"peripheralUUID"] = [(CBPeripheral *)peripheralValue identifier].UUIDString;
            }
            [result addObject:item];
        }
    } @catch (NSException *exception) {
        return @[];
    }
    return result;
}
