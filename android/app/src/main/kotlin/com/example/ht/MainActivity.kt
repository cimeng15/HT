package com.example.ht

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var permissionResult: MethodChannel.Result? = null
    private var wifiCallback: ConnectivityManager.NetworkCallback? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ht/native")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "requestPermissions" -> askPermissions(result)
                    "deviceName" -> result.success("${Build.MANUFACTURER} ${Build.MODEL}")
                    "start" -> {
                        // Tidak berpengaruh di HP hotspot: ia tidak punya jaringan WiFi.
                        bindWifi()
                        askBatteryExemption()
                        val service = Intent(this, IntercomService::class.java)
                        if (Build.VERSION.SDK_INT >= 26) startForegroundService(service)
                        else startService(service)
                        result.success(null)
                    }
                    "stop" -> {
                        stopIntercom()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun granted(permission: String) =
        checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    private fun askPermissions(result: MethodChannel.Result) {
        val wanted = mutableListOf(Manifest.permission.RECORD_AUDIO)
        if (Build.VERSION.SDK_INT >= 31) wanted += Manifest.permission.BLUETOOTH_CONNECT
        if (Build.VERSION.SDK_INT >= 33) wanted += Manifest.permission.POST_NOTIFICATIONS
        val missing = wanted.filterNot { granted(it) }
        if (missing.isEmpty()) {
            result.success(true)
            return
        }
        permissionResult?.success(false)
        permissionResult = result
        requestPermissions(missing.toTypedArray(), 1)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != 1) return
        // Hanya mikrofon yang wajib.
        permissionResult?.success(granted(Manifest.permission.RECORD_AUDIO))
        permissionResult = null
    }

    // Tanpa ini, sebagian HP mematikan jaringan aplikasi saat layar dikunci.
    private var askedBattery = false

    private fun askBatteryExemption() {
        if (askedBattery) return
        askedBattery = true
        if (getSystemService(PowerManager::class.java).isIgnoringBatteryOptimizations(packageName)) return
        startActivity(
            Intent(
                Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                Uri.parse("package:$packageName"),
            ),
        )
    }

    // WiFi hotspot bisa dianggap tanpa internet, lalu data lewat seluler.
    private fun bindWifi() {
        if (wifiCallback != null) return
        val manager = getSystemService(ConnectivityManager::class.java)
        val request = NetworkRequest.Builder()
            .addTransportType(NetworkCapabilities.TRANSPORT_WIFI)
            .removeCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
            .build()
        val callback = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) {
                manager.bindProcessToNetwork(network)
            }

            override fun onLost(network: Network) {
                manager.bindProcessToNetwork(null)
            }
        }
        manager.registerNetworkCallback(request, callback)
        wifiCallback = callback
    }

    private fun stopIntercom() {
        wifiCallback?.let {
            val manager = getSystemService(ConnectivityManager::class.java)
            manager.unregisterNetworkCallback(it)
            manager.bindProcessToNetwork(null)
        }
        wifiCallback = null
        stopService(Intent(this, IntercomService::class.java))
    }

    override fun onDestroy() {
        stopIntercom()
        super.onDestroy()
    }
}
