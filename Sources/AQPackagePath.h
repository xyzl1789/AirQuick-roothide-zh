#pragma once

// Use only for files owned by the bootstrap. System paths such as /var/mobile stay unchanged.
#ifdef __OBJC__
#import "ApelinBootstrap.h"
#define AQPackagePath(literal) ApelinBootstrapPath(literal)
#endif
