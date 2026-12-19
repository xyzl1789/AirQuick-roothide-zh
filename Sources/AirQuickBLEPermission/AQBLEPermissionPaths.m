#import <Foundation/Foundation.h>
#import "../ApelinBootstrap.h"
#import "AQBLEPermissionPaths.h"

static NSString *AQBLEResolvedPath(NSString *logicalPath) {
    static NSString *directory;
    static NSString *marker;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        directory = ApelinBootstrapPath(@"/Library/AirQuick");
        marker = ApelinBootstrapPath(@"/Library/AirQuick/ble-permission-owned");
    });
    return [logicalPath isEqualToString:@"/Library/AirQuick"] ? directory : marker;
}

const char *AQBLEPermissionMarkerDirectory(void) {
    return AQBLEResolvedPath(@"/Library/AirQuick").fileSystemRepresentation;
}

const char *AQBLEPermissionMarkerPath(void) {
    return AQBLEResolvedPath(@"/Library/AirQuick/ble-permission-owned").fileSystemRepresentation;
}
