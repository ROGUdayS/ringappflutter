package com.example.linkhealth

import android.util.Log
import lib.linktop.nexring.api.*

/**
 * OEM Authentication Manager for NexRing SDK V1.4.0
 * 
 * This class handles the complete OEM authentication workflow as described in the SDK guide:
 * 1. Check OEM authentication status
 * 2. Perform OEM authentication if required
 * 3. Handle authentication results and errors
 * 
 * Based on the official NexRing Android SDK Guide V1.4.0
 */
class OemAuthenticationManager {
    
    companion object {
        private const val TAG = "OemAuthenticationManager"
        
        // OEM Authentication step constants (following demo app pattern)
        const val OEM_STEP_CHECK_OEM_AUTHENTICATION_STATUS = 0
        const val OEM_STEP_AUTHENTICATE_OEM = 1
        const val OEM_STEP_TIMESTAMP_SYNC = 2
        const val OEM_STEP_PROCESS_COMPLETED = 3
    }
    
    // Authentication state tracking
    private var currentStep = OEM_STEP_CHECK_OEM_AUTHENTICATION_STATUS
    private var isAuthenticated = false
    private var authenticationInProgress = false
    
    // Callback interface for authentication results
    interface OemAuthenticationListener {
        fun onAuthenticationSuccess()
        fun onAuthenticationFailed(errorCode: Int, errorMessage: String)
        fun onAuthenticationNotRequired()
        fun onAuthenticationProgress(step: Int, message: String)
    }
    
    private var listener: OemAuthenticationListener? = null
    
    /**
     * Set the authentication listener
     */
    fun setListener(listener: OemAuthenticationListener) {
        this.listener = listener
    }
    
    /**
     * Start the OEM authentication process
     * This should be called after completing Bluetooth GATT connection and registering ring service
     */
    fun startAuthentication() {
        if (authenticationInProgress) {
            Log.w(TAG, "Authentication already in progress")
            return
        }
        
        Log.i(TAG, "Starting OEM authentication process...")
        authenticationInProgress = true
        currentStep = OEM_STEP_CHECK_OEM_AUTHENTICATION_STATUS
        
        // Step 1: Check if OEM authentication is required
        checkOemAuthenticationStatus()
    }
    
    /**
     * Step 1: Check if OEM authentication is enabled on the device
     */
    private fun checkOemAuthenticationStatus() {
        Log.i(TAG, "=== STEP 1: CHECKING OEM AUTHENTICATION STATUS ===")
        listener?.onAuthenticationProgress(currentStep, "Checking OEM authentication status...")
        
        try {
            Log.d(TAG, "Calling SDK checkOemAuthenticationStatus...")
            
            // Set a timeout for the status check
            val timeoutHandler = android.os.Handler(android.os.Looper.getMainLooper())
            val timeoutRunnable = Runnable {
                Log.e(TAG, "❌ OEM authentication status check TIMEOUT!")
                handleAuthenticationError(-2, "OEM authentication status check timed out - SDK not responding")
            }
            
            // Set 15 second timeout
            timeoutHandler.postDelayed(timeoutRunnable, 15000)
            
            NexRingManager.get().securityApi().checkOemAuthenticationStatus { isEnabled ->
                // Cancel timeout since we got a response
                timeoutHandler.removeCallbacks(timeoutRunnable)
                
                Log.i(TAG, "=== OEM AUTHENTICATION STATUS RESULT ===")
                Log.i(TAG, "SDK Response: isEnabled = $isEnabled")
                
                if (isEnabled) {
                    Log.w(TAG, "⚠️ OEM authentication IS REQUIRED on this device!")
                    Log.w(TAG, "⚠️ Proceeding to Step 2: Authenticate OEM...")
                    currentStep = OEM_STEP_AUTHENTICATE_OEM
                    authenticateOem()
                } else {
                    Log.i(TAG, "✅ OEM authentication is NOT required on this device")
                    Log.i(TAG, "✅ Device can work normally without authentication")
                    isAuthenticated = true
                    currentStep = OEM_STEP_PROCESS_COMPLETED
                    authenticationInProgress = false
                    listener?.onAuthenticationNotRequired()
                }
                
                Log.i(TAG, "=== STEP 1 COMPLETED ===")
            }
        } catch (e: Exception) {
            Log.e(TAG, "❌ EXCEPTION during OEM authentication status check: ${e.message}")
            e.printStackTrace()
            handleAuthenticationError(-1, "Exception during OEM status check: ${e.message}")
        }
    }
    
    /**
     * Step 2: Perform OEM authentication
     */
    private fun authenticateOem() {
        Log.i(TAG, "=== STEP 2: PERFORMING OEM AUTHENTICATION ===")
        listener?.onAuthenticationProgress(currentStep, "Performing OEM authentication...")
        
        try {
            Log.d(TAG, "Calling SDK authenticateOem...")
            
            // Set a timeout for the authentication
            val timeoutHandler = android.os.Handler(android.os.Looper.getMainLooper())
            val timeoutRunnable = Runnable {
                Log.e(TAG, "❌ OEM authentication TIMEOUT!")
                handleAuthenticationError(-3, "OEM authentication timed out - SDK not responding")
            }
            
            // Set 20 second timeout for authentication
            timeoutHandler.postDelayed(timeoutRunnable, 20000)
            
            NexRingManager.get().securityApi().authenticateOem { authResult ->
                // Cancel timeout since we got a response
                timeoutHandler.removeCallbacks(timeoutRunnable)
                
                Log.i(TAG, "=== OEM AUTHENTICATION RESULT ===")
                Log.i(TAG, "SDK Response: authResult = $authResult")
                
                when (authResult) {
                    OEM_AUTHENTICATION_SUCCESS -> {
                        Log.i(TAG, "✅ OEM authentication SUCCESSFUL!")
                        Log.i(TAG, "✅ Device is now authenticated and ready for use")
                        isAuthenticated = true
                        currentStep = OEM_STEP_TIMESTAMP_SYNC
                        authenticationInProgress = false
                        listener?.onAuthenticationSuccess()
                    }
                    OEM_AUTHENTICATION_FAILED_FOR_CHECK_R2 -> {
                        val errorMsg = "OEM authentication failed - CHECK_R2: Invalid OEM configuration"
                        Log.e(TAG, "❌ $errorMsg")
                        Log.e(TAG, "❌ This usually means the oem_array in configs.xml doesn't match the device")
                        Log.e(TAG, "❌ Check your OEM manufacturer name configuration")
                        handleAuthenticationError(authResult, errorMsg)
                    }
                    OEM_AUTHENTICATION_FAILED_FOR_DECRYPT -> {
                        val errorMsg = "OEM authentication failed - DECRYPT: Decryption error"
                        Log.e(TAG, "❌ $errorMsg")
                        Log.e(TAG, "❌ This usually means the device's OEM data is corrupted")
                        Log.e(TAG, "❌ Contact device manufacturer for support")
                        handleAuthenticationError(authResult, errorMsg)
                    }
                    OEM_AUTHENTICATION_FAILED_FOR_SN_NULL -> {
                        val errorMsg = "OEM authentication failed - SN_NULL: Device serial number is null"
                        Log.e(TAG, "❌ $errorMsg")
                        Log.e(TAG, "❌ This usually means the device is not properly initialized")
                        Log.e(TAG, "❌ Try reconnecting or contact support")
                        handleAuthenticationError(authResult, errorMsg)
                    }
                    else -> {
                        val errorMsg = "OEM authentication failed - Unknown error code: $authResult"
                        Log.e(TAG, "❌ $errorMsg")
                        Log.e(TAG, "❌ This is an unexpected error - check SDK version compatibility")
                        handleAuthenticationError(authResult, errorMsg)
                    }
                }
                
                Log.i(TAG, "=== STEP 2 COMPLETED ===")
            }
        } catch (e: Exception) {
            Log.e(TAG, "❌ EXCEPTION during OEM authentication: ${e.message}")
            e.printStackTrace()
            handleAuthenticationError(-1, "Exception during OEM authentication: ${e.message}")
        }
    }
    
    /**
     * Handle authentication errors
     */
    private fun handleAuthenticationError(errorCode: Int, errorMessage: String) {
        Log.e(TAG, "Authentication error: $errorMessage")
        authenticationInProgress = false
        currentStep = OEM_STEP_CHECK_OEM_AUTHENTICATION_STATUS
        listener?.onAuthenticationFailed(errorCode, errorMessage)
    }
    
    /**
     * Check if the device is currently authenticated
     */
    fun isAuthenticated(): Boolean {
        return isAuthenticated
    }
    
    /**
     * Check if authentication is currently in progress
     */
    fun isAuthenticationInProgress(): Boolean {
        return authenticationInProgress
    }
    
    /**
     * Get the current authentication step
     */
    fun getCurrentStep(): Int {
        return currentStep
    }
    
    /**
     * Reset authentication state (useful for reconnection scenarios)
     */
    fun resetAuthenticationState() {
        Log.d(TAG, "Resetting OEM authentication state")
        isAuthenticated = false
        authenticationInProgress = false
        currentStep = OEM_STEP_CHECK_OEM_AUTHENTICATION_STATUS
    }
    
    /**
     * Get human-readable step description
     */
    fun getStepDescription(step: Int): String {
        return when (step) {
            OEM_STEP_CHECK_OEM_AUTHENTICATION_STATUS -> "Checking OEM authentication status"
            OEM_STEP_AUTHENTICATE_OEM -> "Performing OEM authentication"
            OEM_STEP_TIMESTAMP_SYNC -> "Timestamp synchronization"
            OEM_STEP_PROCESS_COMPLETED -> "Authentication process completed"
            else -> "Unknown step"
        }
    }
}
