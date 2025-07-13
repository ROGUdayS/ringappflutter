Pod::Spec.new do |spec|
  spec.name         = "NexRingSDK"
  spec.version      = "2.0.3"
  spec.summary      = "NexRing SDK for iOS"
  spec.description  = "NexRing SDK for iOS - Bluetooth Low Energy ring device SDK"
  spec.homepage     = "https://www.linktop.com"
  spec.license      = "Commercial"
  spec.author       = { "LinkTop" => "support@linktop.com" }
  spec.platform     = :ios, "13.0"
  spec.source       = { :path => "." }
  
  spec.vendored_libraries = "Libs/libRingSDK_2.0.3.a"
  spec.source_files = "Libs/BLESDK/**/*.h", "Libs/DataBase/**/*.h", "Libs/SleepStagingV2/**/*.h"
  spec.public_header_files = "Libs/BLESDK/**/*.h", "Libs/DataBase/**/*.h", "Libs/SleepStagingV2/**/*.h"
  
  spec.frameworks = "CoreBluetooth", "Foundation"
  spec.libraries = "c++"
  
  spec.requires_arc = true
end 