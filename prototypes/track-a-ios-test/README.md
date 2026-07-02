# Track A iOS Test App Skeleton

Use these files in a new Xcode iOS App project after inspecting
`MobileBluetooth.framework` and `BluetoothManager.framework`.

Current best Track A probe is the C API surface in
`MobileBluetooth.framework`, not the Objective-C `BTLocalDevice` selectors.
The symbol scan found:

- `BTSessionAttachWithQueue`
- `BTLocalDeviceGetDefault`
- `BTLocalDeviceGetAdvertisingStatus`
- `BTLocalDeviceAdvertiseData`
- `BTLocalDeviceRemoveData`
- `BTDeviceSetHIDProperties`
- `BTDeviceGetHIDDeviceBehavior`

## Xcode Steps

1. Create a new iOS App project.
2. Set the minimum deployment target to iOS 16 or newer.
3. Add `ViewController.swift`.
4. Add `MobileBluetooth_Private.h`.
5. Configure the Swift bridging header to include `MobileBluetooth_Private.h`.
6. Add `LiteLaptopTrackA.entitlements` to the target.
7. Replace the placeholder entitlement key with candidate keys found from the
   extracted iOS framework and system daemon entitlement checks.
8. Build and run on the iPhone.

Watch the Xcode console for:

- `dlopen MobileBluetooth failed`
- `BTSessionAttachWithQueue` result codes
- `BTLocalDeviceGetDefault` result codes
- `BTLocalDeviceAdvertiseData` result codes
- sandbox or entitlement violations
- successful calls to candidate selectors

Record each result in `FINDINGS.md`.
