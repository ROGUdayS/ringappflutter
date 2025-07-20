//
//  BluetoothPlugin.m
//  bluetooth_plugin
//

#import "BluetoothPlugin.h"
#import <CoreBluetooth/CoreBluetooth.h>

@interface BluetoothPlugin () <CBCentralManagerDelegate, CBPeripheralDelegate>
@property (nonatomic, strong) CBCentralManager *centralManager;
@property (nonatomic, strong) CBPeripheral *connectedPeripheral;
@property (nonatomic, strong) NSMutableArray *discoveredDevices;
@property (nonatomic, strong) NSMutableDictionary *deviceRSSIs; // Add this line
@property (nonatomic, strong) FlutterMethodChannel *methodChannel;
@property (nonatomic, strong) FlutterEventChannel *stateChannel;
@property (nonatomic, strong) FlutterEventChannel *scanChannel;
@property (nonatomic, strong) FlutterEventChannel *connectionChannel;
@property (nonatomic, strong) FlutterEventSink stateSink;
@property (nonatomic, strong) FlutterEventSink scanSink;
@property (nonatomic, strong) FlutterEventSink connectionSink;
@property (nonatomic, assign) BOOL isScanning;
@property (nonatomic, strong) NSTimer *scanTimer;
@property (nonatomic, strong) NSArray *serviceUUIDs;
@end

@implementation BluetoothPlugin

+ (void)registerWithRegistrar:(NSObject<FlutterPluginRegistrar>*)registrar {
    FlutterMethodChannel* channel = [FlutterMethodChannel
                                    methodChannelWithName:@"bluetooth_service"
                                    binaryMessenger:[registrar messenger]];
    BluetoothPlugin* instance = [[BluetoothPlugin alloc] init];
    instance.methodChannel = channel;
    [registrar addMethodCallDelegate:instance channel:channel];
    
    // Set up event channels
    instance.stateChannel = [FlutterEventChannel eventChannelWithName:@"bluetooth_state" binaryMessenger:[registrar messenger]];
    [instance.stateChannel setStreamHandler:instance];
    
    instance.scanChannel = [FlutterEventChannel eventChannelWithName:@"bluetooth_scan" binaryMessenger:[registrar messenger]];
    [instance.scanChannel setStreamHandler:instance];
    
    instance.connectionChannel = [FlutterEventChannel eventChannelWithName:@"bluetooth_connection" binaryMessenger:[registrar messenger]];
    [instance.connectionChannel setStreamHandler:instance];
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _discoveredDevices = [NSMutableArray array];
        _deviceRSSIs = [NSMutableDictionary dictionary]; // Add this line
        _isScanning = NO;
        
        // Common service UUIDs for health devices and smart rings
        // Focus on the most common ones for better discovery
        _serviceUUIDs = @[
            [CBUUID UUIDWithString:@"180D"], // Heart Rate Service
            [CBUUID UUIDWithString:@"180F"], // Battery Service
            [CBUUID UUIDWithString:@"1812"], // HID Service
            [CBUUID UUIDWithString:@"1800"], // Generic Access Service
            [CBUUID UUIDWithString:@"1801"], // Generic Attribute Service
            [CBUUID UUIDWithString:@"1810"], // Blood Pressure Service
            [CBUUID UUIDWithString:@"1813"], // Scan Parameters Service
            [CBUUID UUIDWithString:@"1814"], // Running Speed and Cadence Service
            [CBUUID UUIDWithString:@"1815"], // Cycling Speed and Cadence Service
            [CBUUID UUIDWithString:@"1816"], // Cycling Power Service
            [CBUUID UUIDWithString:@"1818"], // Weight Scale Service
            [CBUUID UUIDWithString:@"1819"], // Location and Navigation Service
            [CBUUID UUIDWithString:@"181A"], // Environmental Sensing Service
            [CBUUID UUIDWithString:@"181B"], // Body Composition Service
            [CBUUID UUIDWithString:@"181C"], // User Data Service
            [CBUUID UUIDWithString:@"181D"], // Weight Scale Service
            [CBUUID UUIDWithString:@"181E"], // Bond Management Service
            [CBUUID UUIDWithString:@"181F"], // Continuous Glucose Monitoring Service
            [CBUUID UUIDWithString:@"1820"], // Internet Protocol Support Service
            [CBUUID UUIDWithString:@"1821"], // Indoor Positioning Service
            [CBUUID UUIDWithString:@"1822"], // Pulse Oximeter Service
            [CBUUID UUIDWithString:@"1823"], // HTTP Proxy Service
            [CBUUID UUIDWithString:@"1824"], // Transport Discovery Service
            [CBUUID UUIDWithString:@"1825"], // Object Transfer Service
            [CBUUID UUIDWithString:@"1826"], // Fitness Machine Service
            [CBUUID UUIDWithString:@"1827"], // Mesh Provisioning Service
            [CBUUID UUIDWithString:@"1828"], // Mesh Proxy Service
            [CBUUID UUIDWithString:@"1829"], // Reconnection Configuration Service
            [CBUUID UUIDWithString:@"182A"], // Insulin Delivery Service
            [CBUUID UUIDWithString:@"182B"], // Binary Sensor Service
            [CBUUID UUIDWithString:@"182C"], // Emergency Configuration Service
            [CBUUID UUIDWithString:@"182D"], // Physical Activity Monitor Service
            [CBUUID UUIDWithString:@"182E"], // Elapsed Time Service
            [CBUUID UUIDWithString:@"182F"], // Generic Health Thermometer Service
            [CBUUID UUIDWithString:@"1830"], // Hearing Aid Service
            [CBUUID UUIDWithString:@"1831"], // LE Audio Service
        ];
    }
    return self;
}

- (void)handleMethodCall:(FlutterMethodCall*)call result:(FlutterResult)result {
    
    if ([@"test" isEqualToString:call.method]) {
        result(@"Bluetooth plugin is working!");
    } else if ([@"initialize" isEqualToString:call.method]) {
        [self initialize:result];
    } else if ([@"isAvailable" isEqualToString:call.method]) {
        [self isAvailable:result];
    } else if ([@"hasPermissions" isEqualToString:call.method]) {
        [self hasPermissions:result];
    } else if ([@"requestPermissions" isEqualToString:call.method]) {
        [self requestPermissions:result];
    } else if ([@"forceRequestPermissions" isEqualToString:call.method]) {
        [self forceRequestPermissions:result];
    } else if ([@"startScan" isEqualToString:call.method]) {
        [self startScan:result];
    } else if ([@"stopScan" isEqualToString:call.method]) {
        [self stopScan:result];
    } else if ([@"connect" isEqualToString:call.method]) {
        NSString *deviceId = call.arguments[@"deviceId"];
        [self connect:deviceId result:result];
    } else if ([@"disconnect" isEqualToString:call.method]) {
        [self disconnect:result];
    } else if ([@"getConnectedDevice" isEqualToString:call.method]) {
        [self getConnectedDevice:result];
    } else if ([@"bindNewDevice" isEqualToString:call.method]) {
        [self bindNewDevice:result];
    } else if ([@"unbindDevice" isEqualToString:call.method]) {
        [self unbindDevice:result];
    } else if ([@"checkBindingState" isEqualToString:call.method]) {
        [self checkBindingState:result];
    } else if ([@"attemptReconnectToBoundDevice" isEqualToString:call.method]) {
        [self attemptReconnectToBoundDevice:call result:result];
    } else {
        result(FlutterMethodNotImplemented);
    }
}

#pragma mark - Bluetooth Methods

- (void)initialize:(FlutterResult)result {
    if (!self.centralManager) {
        self.centralManager = [[CBCentralManager alloc] initWithDelegate:self queue:nil];
    }
    
    // Send initial state
    [self sendBluetoothState];
    result(@YES);
}

- (void)isAvailable:(FlutterResult)result {
    BOOL available = self.centralManager && self.centralManager.state == CBManagerStatePoweredOn;
    result(@(available));
}

- (void)hasPermissions:(FlutterResult)result {
    // On iOS, permissions are handled automatically by CoreBluetooth
    // We just check if Bluetooth is available
    BOOL hasPermissions = self.centralManager && self.centralManager.state == CBManagerStatePoweredOn;
    result(@(hasPermissions));
}

- (void)requestPermissions:(FlutterResult)result {
    // On iOS, permissions are handled automatically by CoreBluetooth
    // Just return success if Bluetooth is available
    BOOL success = self.centralManager && self.centralManager.state == CBManagerStatePoweredOn;
    result(@(success));
}

- (void)forceRequestPermissions:(FlutterResult)result {
    // On iOS, permissions are handled automatically by CoreBluetooth
    // Just return success if Bluetooth is available
    BOOL success = self.centralManager && self.centralManager.state == CBManagerStatePoweredOn;
    result(@(success));
}

- (void)startScan:(FlutterResult)result {
    if (!self.centralManager || self.centralManager.state != CBManagerStatePoweredOn) {
        result(@NO);
        return;
    }
    
    if (self.isScanning) {
        result(@YES);
        return;
    }
    
    [self.discoveredDevices removeAllObjects];
    self.isScanning = YES;
    
    // Configure scan options for better device discovery on iOS
    NSDictionary *scanOptions = @{
        CBCentralManagerScanOptionAllowDuplicatesKey: @YES
    };
    
    // Start with general scan first (more likely to find devices)
    [self.centralManager scanForPeripheralsWithServices:nil options:scanOptions];
    
    // Also try scanning with specific service UUIDs after a short delay
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (self.isScanning) {
            [self.centralManager scanForPeripheralsWithServices:self.serviceUUIDs options:scanOptions];
        }
    });
    
    // Set up scan timer to restart scanning periodically (iOS limitation)
    // iOS tends to stop scanning after a while, so we restart every 15 seconds
    self.scanTimer = [NSTimer scheduledTimerWithTimeInterval:15.0 target:self selector:@selector(restartScan) userInfo:nil repeats:YES];
    
    result(@YES);
}

- (void)restartScan {
    if (self.isScanning) {
        [self.centralManager stopScan];
        
        // Restart with both general and specific scanning
        NSDictionary *scanOptions = @{
            CBCentralManagerScanOptionAllowDuplicatesKey: @YES
        };
        
        // Start with general scan
        [self.centralManager scanForPeripheralsWithServices:nil options:scanOptions];
        
        // Add service-specific scan after a short delay
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (self.isScanning) {
                [self.centralManager scanForPeripheralsWithServices:self.serviceUUIDs options:scanOptions];
            }
        });
    }
}

- (void)stopScan:(FlutterResult)result {
    if (self.isScanning) {
        [self.centralManager stopScan];
        [self.scanTimer invalidate];
        self.scanTimer = nil;
        self.isScanning = NO;
        [self.discoveredDevices removeAllObjects]; // Clear devices on stop
        [self.deviceRSSIs removeAllObjects]; // Clear RSSIs on stop
    }
    
    result(@YES);
}

- (void)connect:(NSString *)deviceId result:(FlutterResult)result {
    if (!deviceId) {
        result(@NO);
        return;
    }
    
    // Find the device in discovered devices
    CBPeripheral *targetPeripheral = nil;
    for (CBPeripheral *peripheral in self.discoveredDevices) {
        if ([peripheral.identifier.UUIDString isEqualToString:deviceId]) {
            targetPeripheral = peripheral;
            break;
        }
    }
    
    if (!targetPeripheral) {
        result(@NO);
        return;
    }
    
    // Send connecting state
    [self sendConnectionState:@"connecting"];
    
    // Connect to the peripheral
    [self.centralManager connectPeripheral:targetPeripheral options:nil];
    
    result(@YES);
}

- (void)disconnect:(FlutterResult)result {
    if (self.connectedPeripheral) {
        [self sendConnectionState:@"disconnecting"];
        [self.centralManager cancelPeripheralConnection:self.connectedPeripheral];
    }
    
    result(@YES);
}

- (void)getConnectedDevice:(FlutterResult)result {
    if (self.connectedPeripheral) {
        NSDictionary *deviceInfo = @{
            @"id": self.connectedPeripheral.identifier.UUIDString,
            @"name": self.connectedPeripheral.name ?: @"Unknown Device",
            @"rssi": @(-100), // Default RSSI
            @"isConnectable": @YES
        };
        result(deviceInfo);
    } else {
        result(nil);
    }
}

- (void)bindNewDevice:(FlutterResult)result {
    // iOS implementation - for now just return success
    // TODO: Implement actual binding logic when iOS SDK is available
    NSLog(@"BluetoothPlugin: Bind new device command requested (iOS)");
    result(@YES);
}

- (void)unbindDevice:(FlutterResult)result {
    // iOS implementation - for now just return success
    // TODO: Implement actual unbinding logic when iOS SDK is available
    NSLog(@"BluetoothPlugin: Unbind device command requested (iOS)");
    result(@YES);
}

- (void)checkBindingState:(FlutterResult)result {
    // iOS implementation - for now just return false
    // TODO: Implement actual binding state check when iOS SDK is available
    NSLog(@"BluetoothPlugin: Check binding state command requested (iOS)");
    result(@NO);
}

- (void)attemptReconnectToBoundDevice:(FlutterMethodCall*)call result:(FlutterResult)result {
    // iOS implementation - for now just return false
    // TODO: Implement actual reconnection logic when iOS SDK is available
    NSString *deviceId = call.arguments[@"deviceId"];
    NSLog(@"BluetoothPlugin: Attempt reconnect to bound device command requested (iOS) for device: %@", deviceId);
    result(@NO);
}

#pragma mark - CBCentralManagerDelegate

- (void)centralManagerDidUpdateState:(CBCentralManager *)central {
    [self sendBluetoothState];
}

- (void)centralManager:(CBCentralManager *)central didDiscoverPeripheral:(CBPeripheral *)peripheral advertisementData:(NSDictionary<NSString *,id> *)advertisementData RSSI:(NSNumber *)RSSI {
    // Track latest RSSI for each device
    if (peripheral.identifier.UUIDString) {
        self.deviceRSSIs[peripheral.identifier.UUIDString] = RSSI ?: @(-100);
    }
    
    // Check if we already have this device
    for (CBPeripheral *existingPeripheral in self.discoveredDevices) {
        if ([existingPeripheral.identifier isEqual:peripheral.identifier]) {
            return;
        }
    }
    
    // Check if this looks like a smart ring
    BOOL isSmartRing = [self isSmartRing:peripheral advertisementData:advertisementData];
    
    // Only add smart rings
    if (isSmartRing) {
        // Add to discovered devices
        [self.discoveredDevices addObject:peripheral];
        
        // Send scan results
        if (self.scanSink) {
            NSMutableArray *devices = [NSMutableArray array];
            for (CBPeripheral *device in self.discoveredDevices) {
                NSNumber *deviceRSSI = self.deviceRSSIs[device.identifier.UUIDString] ?: @(-100);
                [devices addObject:@{
                    @"id": device.identifier.UUIDString,
                    @"name": device.name ?: @"Unknown Device",
                    @"rssi": deviceRSSI,
                    @"isConnectable": @YES
                }];
            }
            self.scanSink(devices);
        }
    }
}

- (BOOL)isSmartRing:(CBPeripheral *)peripheral advertisementData:(NSDictionary *)advertisementData {
    NSString *deviceName = peripheral.name ?: @"";
    
    // Show all devices with names (let Flutter handle platform-specific filtering)
    // This ensures Android keeps its original behavior while iOS can be filtered in Flutter
    return deviceName.length > 0;
}

- (void)centralManager:(CBCentralManager *)central didConnectPeripheral:(CBPeripheral *)peripheral {
    self.connectedPeripheral = peripheral;
    peripheral.delegate = self;
    
    [self sendConnectionState:@"connected"];
}

- (void)centralManager:(CBCentralManager *)central didFailToConnectPeripheral:(CBPeripheral *)peripheral error:(NSError *)error {
    [self sendConnectionState:@"disconnected"];
}

- (void)centralManager:(CBCentralManager *)central didDisconnectPeripheral:(CBPeripheral *)peripheral error:(NSError *)error {
    self.connectedPeripheral = nil;
    [self sendConnectionState:@"disconnected"];
}

#pragma mark - Helper Methods

- (void)sendBluetoothState {
    if (!self.stateSink) return;
    
    NSString *state;
    switch (self.centralManager.state) {
        case CBManagerStateUnknown:
            state = @"unknown";
            break;
        case CBManagerStateResetting:
            state = @"unavailable";
            break;
        case CBManagerStateUnsupported:
            state = @"unavailable";
            break;
        case CBManagerStateUnauthorized:
            state = @"unauthorized";
            break;
        case CBManagerStatePoweredOff:
            state = @"off";
            break;
        case CBManagerStatePoweredOn:
            state = @"on";
            break;
        default:
            state = @"unknown";
            break;
    }
    
    self.stateSink(state);
}

- (void)sendConnectionState:(NSString *)state {
    if (self.connectionSink) {
        self.connectionSink(state);
    }
}

#pragma mark - FlutterStreamHandler

- (FlutterError*)onListenWithArguments:(id)arguments eventSink:(FlutterEventSink)events {
    // Use the event channel instance to determine which sink to set
    // This plugin only ever has one instance, so we can check which channel is being listened to
    if (self.stateSink == nil) {
        self.stateSink = events;
        [self sendBluetoothState];
    } else if (self.scanSink == nil) {
        self.scanSink = events;
    } else if (self.connectionSink == nil) {
        self.connectionSink = events;
        [self sendConnectionState:@"disconnected"];
    }
    return nil;
}

- (FlutterError*)onCancelWithArguments:(id)arguments {
    if ([arguments isKindOfClass:[NSString class]]) {
        NSString *channelName = (NSString *)arguments;
        if ([channelName isEqualToString:@"bluetooth_state"]) {
            self.stateSink = nil;
        } else if ([channelName isEqualToString:@"bluetooth_scan"]) {
            self.scanSink = nil;
        } else if ([channelName isEqualToString:@"bluetooth_connection"]) {
            self.connectionSink = nil;
        }
    }
    return nil;
}

@end 