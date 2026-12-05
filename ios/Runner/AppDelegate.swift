import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let apps = ["Google Pay": "gpay://upi/pay", "PhonePe": "phonepe://upi/pay",
                "Paytm": "paytmmp://upi/pay"]
    let channel = FlutterMethodChannel(name: "trackit/upi",
                                       binaryMessenger: engineBridge.applicationRegistrar.messenger())
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "apps":
        result(apps.filter { UIApplication.shared.canOpenURL(URL(string: $0.value)!) })
      case "open":
        guard let link = call.arguments as? String,
              let url = URL(string: link),
              apps.values.contains(where: { link.hasPrefix($0 + "?") }) else {
          result(FlutterError(code: "invalid_link", message: "Invalid UPI payment link.", details: nil))
          return
        }
        UIApplication.shared.open(url, options: [:]) { opened in
          if opened { result(nil) } else {
            result(FlutterError(code: "launch_failed", message: "Could not open the UPI app.", details: nil))
          }
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
