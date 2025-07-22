import Flutter
import UIKit

public class NexRingPlugin: NSObject, FlutterPlugin {
    public static func register(with registrar: FlutterPluginRegistrar) {
        // Register the NexRingService
        NexRingService.register(with: registrar)
    }
    
    public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        // This will be handled by NexRingService
        result(FlutterMethodNotImplemented)
    }
} 