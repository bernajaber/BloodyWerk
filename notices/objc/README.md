# Blood Objective-C block support

[packages/objc/block.blood](../../packages/objc/block.blood) adapts the heap block handle and release code from [Anomaly’s Blood package](https://github.com/anomalyco/blood/blob/427981f4d5a53da52eaa1f70b75170bd23c2de46/pkg/objc/block.blood). The source is pinned to [v0.0.25](https://github.com/anomalyco/blood/tree/427981f4d5a53da52eaa1f70b75170bd23c2de46/pkg/objc), commit `427981f4d5a53da52eaa1f70b75170bd23c2de46`.

Copyright (c) 2026 Anomaly. See the [original MIT license](LICENSE) and [upstream license](https://github.com/anomalyco/blood/blob/427981f4d5a53da52eaa1f70b75170bd23c2de46/LICENSE).

BloodyWerk retains the compiler-recognized linear `objc.ObjcBlock<Sig>` type and the private raw block representation. It calls `_Block_release` directly through the macOS service, omits unrelated runtime layers and class-building helpers, and adds `hold_object` to pin native callback queues with `objc_setAssociatedObject`. The compiler creates and copies the blocks. No generated C source is bundled.

Blood 0.0.25 rejects the external package’s unrelated `std.Unsafe` class-builder helpers in native test discovery. This small local package keeps that authority outside the vendored code. Revisit the subset when changing Blood versions. Review block lifetime and origin checks, rerun the native voice callback tests, and refresh this notice and license with any upstream changes.
