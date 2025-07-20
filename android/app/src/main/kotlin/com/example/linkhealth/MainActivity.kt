package com.example.linkhealth

import android.content.pm.PackageManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var bluetoothPlugin: BluetoothPlugin? = null
    
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        
        // Register the Bluetooth plugin
        bluetoothPlugin = BluetoothPlugin()
        flutterEngine.plugins.add(bluetoothPlugin!!)
    }
    
    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        
        // Pass permission results to the Bluetooth plugin
        bluetoothPlugin?.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }
    
    override fun onDestroy() {
        super.onDestroy()
        
        // Clean up Bluetooth plugin when app is being destroyed
        bluetoothPlugin?.onAppDestroy()
    }
}
