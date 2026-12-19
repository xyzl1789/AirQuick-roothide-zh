#pragma once

// Only for package-owned files. iOS paths (e.g. /var/mobile) stay unchanged.
#ifdef THEOS_PACKAGE_SCHEME_ROOTHIDE
#include <roothide.h>
#define AQPackagePath(literal) jbroot(literal)
#elif defined(__OBJC__)
#define AQPackagePath(literal) @"/var/jb" literal
#else
#define AQPackagePath(literal) "/var/jb" literal
#endif
