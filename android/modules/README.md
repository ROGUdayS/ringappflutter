- **ecgAlgo**: The local ECG algorithm library.
- **oemAuth**: The library required for OEM authentication when the device is connected.
- **sdk**: The basic SDK library for the ring.
- **sleepAlgo**: The sleep analysis algorithm library.

In addition to the **sdk** and **sleepAlgo** modules, which must be integrated into your project, the other two modules are as follows:
1. **ecgAlgo** depends on whether you need to perform local filtering on the ECG data. 
   If not, you can ignore it. Of course, if your ring model does not support the ECG function, you can ignore it directly.
2. **oemAuth** depends on whether your ring has enabled OEM authentication. If not, you can ignore it directly.