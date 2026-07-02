import UIKit
import Darwin

final class ViewController: UIViewController {
    private var session: UnsafeMutablePointer<BTSessionImpl>?
    private var localDevice: UnsafeMutablePointer<BTLocalDeviceImpl>?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        runMobileBluetoothProbe()
    }

    private func runMobileBluetoothProbe() {
        guard dlopen("/System/Library/PrivateFrameworks/MobileBluetooth.framework/MobileBluetooth", RTLD_NOW) != nil else {
            let error = dlerror().map { String(cString: $0) } ?? "unknown"
            print("dlopen MobileBluetooth failed: \(error)")
            return
        }

        let queue = DispatchQueue(label: "lite-laptop.mobile-bluetooth")
        let attachResult = BTSessionAttachWithQueue(
            &session,
            "lite-laptop-track-a",
            queue,
            { _, event, result, _ in
                print("BT session event: \(event), result: \(result)")
            },
            nil
        )
        print("BTSessionAttachWithQueue result: \(attachResult), session: \(String(describing: session))")
        guard attachResult == 0, let session else {
            return
        }

        var device: UnsafeMutablePointer<BTLocalDeviceImpl>?
        let defaultResult = BTLocalDeviceGetDefault(session, &device)
        localDevice = device
        print("BTLocalDeviceGetDefault result: \(defaultResult), device: \(String(describing: device))")
        guard defaultResult == 0, let device else {
            return
        }

        var advertising: Int32 = 0
        let advertisingResult = BTLocalDeviceGetAdvertisingStatus(device, &advertising)
        print("BTLocalDeviceGetAdvertisingStatus result: \(advertisingResult), advertising: \(advertising)")

        print("Skipping BTLocalDeviceAdvertiseData on first launch; call attemptAdvertiseData() only after attach/default/status work.")
    }

    private func attemptAdvertiseData() {
        guard let device = localDevice else {
            print("No local device available")
            return
        }

        var testPayload: [UInt8] = [0x02, 0x01, 0x06]
        let advertiseResult = testPayload.withUnsafeMutableBytes { buffer in
            BTLocalDeviceAdvertiseData(device, buffer.baseAddress, UInt32(buffer.count))
        }
        print("BTLocalDeviceAdvertiseData test result: \(advertiseResult)")
    }

    deinit {
        if let session {
            print("BTSessionDetachWithQueue result: \(BTSessionDetachWithQueue(session))")
        }
    }
}
