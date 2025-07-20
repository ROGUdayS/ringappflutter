package com.example.linkhealth

import android.app.*
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCallback
import android.bluetooth.BluetoothGattCharacteristic
import android.bluetooth.BluetoothGattDescriptor
import android.bluetooth.BluetoothGattService
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.util.Log
import androidx.core.app.NotificationCompat
import java.util.*

class BluetoothBackgroundService : Service() {
    
    companion object {
        private const val TAG = "BluetoothBackgroundService"
        private const val NOTIFICATION_ID = 1001
        private const val CHANNEL_ID = "bluetooth_service_channel"
        private const val CHANNEL_NAME = "Bluetooth Service"
        
        // Actions
        const val ACTION_START_SERVICE = "com.example.linkhealth.START_BLUETOOTH_SERVICE"
        const val ACTION_STOP_SERVICE = "com.example.linkhealth.STOP_BLUETOOTH_SERVICE"
        const val ACTION_RECONNECT = "com.example.linkhealth.RECONNECT"
        
        // Extras
        const val EXTRA_DEVICE_ID = "device_id"
        const val EXTRA_DEVICE_NAME = "device_name"
        
        private var isServiceRunning = false
        private var connectedDeviceId: String? = null
        private var bluetoothGatt: BluetoothGatt? = null
        
        fun isRunning(): Boolean = isServiceRunning
        
        fun getConnectedDevice(): String? = connectedDeviceId
        
        fun getGattConnection(): BluetoothGatt? = bluetoothGatt
        
        fun isConnectionActive(): Boolean {
            return isServiceRunning && bluetoothGatt != null && connectedDeviceId != null
        }
    }
    
    private var connectedDeviceName: String? = null
    private var bluetoothAdapter: BluetoothAdapter? = null
    private var reconnectHandler: Handler? = null
    private var reconnectRunnable: Runnable? = null
    
    // Reconnection settings
    private val reconnectDelayMs = 5000L // 5 seconds
    private val maxReconnectAttempts = 10
    private var reconnectAttempts = 0
    
    override fun onCreate() {
        super.onCreate()
        Log.d(TAG, "Service created")
        createNotificationChannel()
        reconnectHandler = Handler(Looper.getMainLooper())
        
        // Initialize Bluetooth adapter
        val bluetoothManager = getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager
        bluetoothAdapter = bluetoothManager.adapter
    }
    
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        Log.d(TAG, "Service started with action: ${intent?.action}")
        
        when (intent?.action) {
            ACTION_START_SERVICE -> {
                val deviceId = intent.getStringExtra(EXTRA_DEVICE_ID)
                val deviceName = intent.getStringExtra(EXTRA_DEVICE_NAME)
                
                if (deviceId != null) {
                    startForegroundService(deviceId, deviceName)
                } else {
                    Log.e(TAG, "Device ID is required to start service")
                    stopSelf()
                }
            }
            ACTION_STOP_SERVICE -> {
                stopForegroundService()
            }
            ACTION_RECONNECT -> {
                attemptReconnection()
            }
        }
        
        return START_STICKY // Restart service if killed by system
    }
    
    override fun onBind(intent: Intent?): IBinder? = null
    
    override fun onDestroy() {
        Log.d(TAG, "Service destroyed")
        isServiceRunning = false
        cleanupBluetoothConnection()
        reconnectHandler?.removeCallbacksAndMessages(null)
        super.onDestroy()
    }
    
    private fun startForegroundService(deviceId: String, deviceName: String?) {
        Log.d(TAG, "Starting foreground service for device: $deviceId")
        
        connectedDeviceId = deviceId
        connectedDeviceName = deviceName ?: "Smart Ring"
        isServiceRunning = true
        
        // Create and show notification
        val notification = createNotification()
        startForeground(NOTIFICATION_ID, notification)
        
        // Attempt to establish connection
        establishConnection()
    }
    
    private fun stopForegroundService() {
        Log.d(TAG, "Stopping foreground service")
        isServiceRunning = false
        cleanupBluetoothConnection()
        stopForeground(true)
        stopSelf()
    }
    
    private fun establishConnection() {
        Log.d(TAG, "Establishing Bluetooth connection")
        
        try {
            if (bluetoothAdapter == null || !bluetoothAdapter!!.isEnabled) {
                Log.e(TAG, "Bluetooth adapter is null or disabled")
                scheduleReconnection()
                return
            }
            
            val device = bluetoothAdapter!!.getRemoteDevice(connectedDeviceId)
            
            // Connect with autoConnect = true for better stability and persistence
            // This ensures the connection persists even when the app is closed
            bluetoothGatt = device.connectGatt(this, true, gattCallback, BluetoothDevice.TRANSPORT_LE)
            
            Log.d(TAG, "GATT connection initiated with autoConnect=true")
            
        } catch (e: Exception) {
            Log.e(TAG, "Error establishing connection: ${e.message}")
            scheduleReconnection()
        }
    }
    
    private val gattCallback = object : BluetoothGattCallback() {
        override fun onConnectionStateChange(gatt: BluetoothGatt, status: Int, newState: Int) {
            Log.d(TAG, "Connection state changed - status: $status, newState: $newState")
            
            when (newState) {
                BluetoothProfile.STATE_CONNECTED -> {
                    Log.d(TAG, "Connected to GATT server")
                    reconnectAttempts = 0 // Reset reconnect attempts on successful connection
                    
                    // Request MTU negotiation
                    gatt.requestMtu(512)
                    
                    // Update notification
                    updateNotification("Connected to ${connectedDeviceName}")
                }
                BluetoothProfile.STATE_DISCONNECTED -> {
                    Log.d(TAG, "Disconnected from GATT server")
                    
                    if (isServiceRunning) {
                        // Only attempt reconnection if service is still running
                        scheduleReconnection()
                    }
                    
                    updateNotification("Disconnected from ${connectedDeviceName}")
                }
                BluetoothProfile.STATE_CONNECTING -> {
                    updateNotification("Connecting to ${connectedDeviceName}...")
                }
                BluetoothProfile.STATE_DISCONNECTING -> {
                    updateNotification("Disconnecting from ${connectedDeviceName}...")
                }
            }
        }
        
        override fun onMtuChanged(gatt: BluetoothGatt, mtu: Int, status: Int) {
            Log.d(TAG, "MTU changed - mtu: $mtu, status: $status")
            
            if (status == BluetoothGatt.GATT_SUCCESS) {
                Log.d(TAG, "MTU negotiation successful, MTU size: $mtu")
                gatt.discoverServices()
            } else {
                Log.w(TAG, "MTU negotiation failed, still attempting service discovery")
                gatt.discoverServices()
            }
        }
        
        override fun onServicesDiscovered(gatt: BluetoothGatt, status: Int) {
            Log.d(TAG, "Services discovered - status: $status")
            
            if (status == BluetoothGatt.GATT_SUCCESS) {
                Log.d(TAG, "Services discovered successfully")
                updateNotification("Connected to ${connectedDeviceName}")
                
                // Start periodic health monitoring
                startHealthMonitoring()
            } else {
                Log.e(TAG, "Service discovery failed with status: $status")
                updateNotification("Connection failed")
            }
        }
    }
    
    private fun scheduleReconnection() {
        if (!isServiceRunning || reconnectAttempts >= maxReconnectAttempts) {
            Log.d(TAG, "Not scheduling reconnection - service stopped or max attempts reached")
            return
        }
        
        reconnectAttempts++
        Log.d(TAG, "Scheduling reconnection attempt $reconnectAttempts/$maxReconnectAttempts in ${reconnectDelayMs}ms")
        
        reconnectRunnable = Runnable {
            if (isServiceRunning) {
                attemptReconnection()
            }
        }
        
        reconnectHandler?.postDelayed(reconnectRunnable!!, reconnectDelayMs)
        updateNotification("Reconnecting to ${connectedDeviceName}... (Attempt $reconnectAttempts)")
    }
    
    private fun attemptReconnection() {
        Log.d(TAG, "Attempting reconnection")
        
        if (!isServiceRunning) {
            Log.d(TAG, "Service not running, skipping reconnection")
            return
        }
        
        // Clean up existing connection
        cleanupBluetoothConnection()
        
        // Wait a bit before attempting new connection
        reconnectHandler?.postDelayed({
            if (isServiceRunning) {
                establishConnection()
            }
        }, 1000)
    }
    
    private fun cleanupBluetoothConnection() {
        try {
            // Only clean up if we're actually stopping the service
            if (!isServiceRunning) {
                Log.d(TAG, "Service stopping, cleaning up Bluetooth connection")
                bluetoothGatt?.let {
                    it.disconnect()
                    it.close()
                }
                bluetoothGatt = null
                connectedDeviceId = null
            } else {
                Log.d(TAG, "Service still running, keeping connection alive")
            }
            
        } catch (e: Exception) {
            Log.e(TAG, "Error during connection cleanup: ${e.message}")
        }
    }
    
    private fun startHealthMonitoring() {
        // Start periodic health data collection
        // This could include heart rate, steps, etc.
        Log.d(TAG, "Health monitoring started")
        
        // For now, just update the notification periodically to show the service is active
        reconnectHandler?.postDelayed(object : Runnable {
            override fun run() {
                if (isServiceRunning) {
                    Log.d(TAG, "Background service is active and maintaining connection")
                    updateNotification("${connectedDeviceName} - Connected")
                }
                
                // Schedule next check
                if (isServiceRunning) {
                    reconnectHandler?.postDelayed(this, 300000) // Every 5 minutes
                }
            }
        }, 60000) // First check after 1 minute
    }
    
    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                CHANNEL_NAME,
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Keeps Bluetooth connection active"
                setShowBadge(false)
            }
            
            val notificationManager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            notificationManager.createNotificationChannel(channel)
        }
    }
    
    private fun createNotification(): Notification {
        val intent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK
        }
        
        val pendingIntent = PendingIntent.getActivity(
            this, 0, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("Smart Ring Connected")
            .setContentText("Maintaining connection to ${connectedDeviceName ?: "Smart Ring"}")
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .setContentIntent(pendingIntent)
            .setOngoing(true)
            .setAutoCancel(false)
            .build()
    }
    
    private fun updateNotification(status: String) {
        val notification = NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("Smart Ring")
            .setContentText(status)
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .setOngoing(true)
            .setAutoCancel(false)
            .build()
        
        val notificationManager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        notificationManager.notify(NOTIFICATION_ID, notification)
    }
} 