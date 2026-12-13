package com.example.acpair_teknisi

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.location.Geocoder
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.net.Uri
import android.os.Bundle
import android.os.Looper
import java.util.Locale
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "acpair_teknisi/gps"
    private val permissionRequestCode = 4102
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var latestLocation: Location? = null
    private var locationListener: LocationListener? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call: MethodCall, result: MethodChannel.Result ->
                when (call.method) {
                    "getCurrentPosition" -> handleGetCurrentPosition(result)
                    "requestLocationPermission" -> handleRequestPermission(result)
                    "openExternalMaps" -> handleOpenExternalMaps(call, result)
                    else -> result.notImplemented()
                }
            }
    }

    private fun hasLocationPermission(): Boolean {
        val fine = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.ACCESS_FINE_LOCATION
        ) == PackageManager.PERMISSION_GRANTED
        val coarse = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.ACCESS_COARSE_LOCATION
        ) == PackageManager.PERMISSION_GRANTED
        return fine || coarse
    }

    private fun handleOpenExternalMaps(call: MethodCall, result: MethodChannel.Result) {
        val lat = call.argument<Double>("latitude")
        val lng = call.argument<Double>("longitude")
        if (lat == null || lng == null || lat.isNaN() || lng.isNaN()) {
            result.success(false)
            return
        }

        val rawLabel = call.argument<String>("label")?.trim().orEmpty()
        val encodedLabel = Uri.encode(if (rawLabel.isNotEmpty()) rawLabel else "Lokasi Pelanggan")

        val intents = listOf(
            Intent(
                Intent.ACTION_VIEW,
                Uri.parse("google.navigation:q=$lat,$lng")
            ).apply {
                setPackage("com.google.android.apps.maps")
            },
            Intent(
                Intent.ACTION_VIEW,
                Uri.parse("geo:$lat,$lng?q=$lat,$lng($encodedLabel)")
            ),
            Intent(
                Intent.ACTION_VIEW,
                Uri.parse("https://www.google.com/maps/dir/?api=1&destination=$lat,$lng")
            )
        )

        for (intent in intents) {
            try {
                startActivity(intent)
                result.success(true)
                return
            } catch (_: ActivityNotFoundException) {
            } catch (_: Exception) {
            }
        }

        result.success(false)
    }

    private fun handleRequestPermission(result: MethodChannel.Result) {
        if (hasLocationPermission()) {
            startPassiveLocationUpdates()
            result.success(true)
            return
        }
        pendingPermissionResult = result
        ActivityCompat.requestPermissions(
            this,
            arrayOf(
                Manifest.permission.ACCESS_FINE_LOCATION,
                Manifest.permission.ACCESS_COARSE_LOCATION
            ),
            permissionRequestCode
        )
    }

    private fun handleGetCurrentPosition(result: MethodChannel.Result) {
        if (!hasLocationPermission()) {
            ActivityCompat.requestPermissions(
                this,
                arrayOf(
                    Manifest.permission.ACCESS_FINE_LOCATION,
                    Manifest.permission.ACCESS_COARSE_LOCATION
                ),
                permissionRequestCode
            )
            result.error("PERMISSION_DENIED", "Izin lokasi GPS belum diberikan.", null)
            return
        }

        startPassiveLocationUpdates()

        val loc = resolveBestLocation()
        if (loc != null) {
            result.success(buildLocationPayload(loc))
            return
        }

        // Request single immediate update if no cached location exists yet
        val locationManager = getSystemService(Context.LOCATION_SERVICE) as? LocationManager
        if (locationManager == null) {
            result.error("NO_LOCATION_SERVICE", "LocationManager tidak tersedia.", null)
            return
        }

        val provider = when {
            locationManager.isProviderEnabled(LocationManager.GPS_PROVIDER) ->
                LocationManager.GPS_PROVIDER
            locationManager.isProviderEnabled(LocationManager.NETWORK_PROVIDER) ->
                LocationManager.NETWORK_PROVIDER
            else -> LocationManager.PASSIVE_PROVIDER
        }

        var completed = false
        val singleListener = object : LocationListener {
            override fun onLocationChanged(location: Location) {
                latestLocation = location
                if (!completed) {
                    completed = true
                    locationManager.removeUpdates(this)
                    result.success(buildLocationPayload(location))
                }
            }

            @Deprecated("Deprecated in Java")
            override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}
            override fun onProviderEnabled(provider: String) {}
            override fun onProviderDisabled(provider: String) {}
        }

        try {
            locationManager.requestLocationUpdates(
                provider,
                0L,
                0f,
                singleListener,
                Looper.getMainLooper()
            )
            window.decorView.postDelayed({
                if (!completed) {
                    completed = true
                    locationManager.removeUpdates(singleListener)
                    val fallback = resolveBestLocation()
                    if (fallback != null) {
                        result.success(buildLocationPayload(fallback))
                    } else {
                        result.error("TIMEOUT", "Sensor GPS belum merespons.", null)
                    }
                }
            }, 2500L)
        } catch (e: SecurityException) {
            result.error("SECURITY_ERROR", e.message, null)
        } catch (e: Exception) {
            result.error("GPS_ERROR", e.message, null)
        }
    }

    private fun startPassiveLocationUpdates() {
        if (!hasLocationPermission() || locationListener != null) return
        val locationManager = getSystemService(Context.LOCATION_SERVICE) as? LocationManager ?: return

        val listener = object : LocationListener {
            override fun onLocationChanged(location: Location) {
                latestLocation = location
            }

            @Deprecated("Deprecated in Java")
            override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}
            override fun onProviderEnabled(provider: String) {}
            override fun onProviderDisabled(provider: String) {}
        }

        try {
            if (locationManager.isProviderEnabled(LocationManager.GPS_PROVIDER)) {
                locationManager.requestLocationUpdates(
                    LocationManager.GPS_PROVIDER,
                    3000L,
                    2f,
                    listener,
                    Looper.getMainLooper()
                )
            }
            if (locationManager.isProviderEnabled(LocationManager.NETWORK_PROVIDER)) {
                locationManager.requestLocationUpdates(
                    LocationManager.NETWORK_PROVIDER,
                    3000L,
                    2f,
                    listener,
                    Looper.getMainLooper()
                )
            }
            locationListener = listener
        } catch (_: Exception) {
        }
    }

    private fun resolveBestLocation(): Location? {
        if (!hasLocationPermission()) return null
        val locationManager = getSystemService(Context.LOCATION_SERVICE) as? LocationManager ?: return latestLocation

        val providers = listOf(
            LocationManager.GPS_PROVIDER,
            LocationManager.NETWORK_PROVIDER,
            LocationManager.PASSIVE_PROVIDER
        )

        var bestLocation: Location? = latestLocation
        for (provider in providers) {
            try {
                val loc = locationManager.getLastKnownLocation(provider) ?: continue
                if (bestLocation == null || loc.time > bestLocation.time) {
                    bestLocation = loc
                }
            } catch (_: SecurityException) {
            } catch (_: Exception) {
            }
        }
        if (bestLocation != null) {
            latestLocation = bestLocation
        }
        return bestLocation
    }

    private fun buildLocationPayload(loc: Location): Map<String, Any?> {
        var cityName = ""
        try {
            val geocoder = Geocoder(this, Locale("id", "ID"))
            @Suppress("DEPRECATION")
            val addresses = geocoder.getFromLocation(loc.latitude, loc.longitude, 1)
            if (!addresses.isNullOrEmpty()) {
                val addr = addresses[0]
                val rawCity = addr.subAdminArea ?: addr.locality ?: addr.adminArea ?: ""
                cityName = rawCity
                    .replace(Regex("^(Kota|Kabupaten|Kab\\.)\\s+", RegexOption.IGNORE_CASE), "")
                    .trim()
            }
        } catch (_: Exception) {
        }

        return mapOf(
            "latitude" to loc.latitude,
            "longitude" to loc.longitude,
            "accuracy" to loc.accuracy.toDouble(),
            "timestamp" to loc.time,
            "city" to cityName
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == permissionRequestCode) {
            val granted = grantResults.isNotEmpty() &&
                grantResults.any { it == PackageManager.PERMISSION_GRANTED }
            if (granted) {
                startPassiveLocationUpdates()
            }
            pendingPermissionResult?.success(granted)
            pendingPermissionResult = null
        }
    }

    override fun onDestroy() {
        val locationManager = getSystemService(Context.LOCATION_SERVICE) as? LocationManager
        locationListener?.let { locationManager?.removeUpdates(it) }
        locationListener = null
        super.onDestroy()
    }
}
