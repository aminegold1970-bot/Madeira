// iOS 16.x libc++ does not export std::pmr::memory_resource's RTTI symbol,
// but C++ objects built against the newer iOS SDK reference it. Define the
// missing Itanium ABI symbols locally so dyld can launch Madeira on iOS 16.4.
// This shim has no dependency on the pmr implementation itself.

#include <typeinfo>

namespace {

class MadeiraMemoryResourceTypeInfo : public std::type_info {
public:
    MadeiraMemoryResourceTypeInfo() : std::type_info("NSt3__13pmr15memory_resourceE") {}
};

} // namespace

extern "C" {

// Mach-O symbol: __ZTSNSt3__13pmr15memory_resourceE
__attribute__((visibility("default"), used))
char _ZTSNSt3__13pmr15memory_resourceE[] = "NSt3__13pmr15memory_resourceE";

// Mach-O symbol: __ZTINSt3__13pmr15memory_resourceE
__attribute__((visibility("default"), used))
MadeiraMemoryResourceTypeInfo _ZTINSt3__13pmr15memory_resourceE;

// iOS 16's libc++ also lacks the base-object destructor. The base is empty,
// so a no-op with the Itanium ABI name is sufficient for derived destructors.
// Mach-O symbol: __ZNSt3__13pmr15memory_resourceD2Ev
__attribute__((visibility("default"), used))
void _ZNSt3__13pmr15memory_resourceD2Ev(void *) noexcept {}

} // extern "C"
