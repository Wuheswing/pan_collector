import Flutter
import UIKit
import WebKit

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

    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "PanCollectorCookieBridge") {
      let channel = FlutterMethodChannel(
        name: "com.pancollector/cookies",
        binaryMessenger: registrar.messenger()
      )
      channel.setMethodCallHandler { call, result in
        if call.method == "getCookies" {
          let args = call.arguments as? [String: Any]
          let domains = args?["domains"] as? [String] ?? []
          DispatchQueue.main.async {
            WKWebsiteDataStore.default().httpCookieStore.getAllCookies { cookies in
              let matched = cookies.filter { cookie in
                if domains.isEmpty { return true }
                let host = cookie.domain.lowercased()
                return domains.contains { d in
                  host.contains(d.lowercased())
                }
              }
              let header = matched.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
              result(header)
            }
          }
        } else {
          result(FlutterMethodNotImplemented)
        }
      }
    }
  }
}
