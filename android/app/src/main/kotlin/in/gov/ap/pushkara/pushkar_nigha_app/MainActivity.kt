package `in`.gov.ap.pushkara.pushkar_nigha_app

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Color
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.media.AudioAttributes
import android.media.MediaMetadataRetriever
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

class MainActivity : FlutterActivity() {
    companion object {
        private const val LOCATION_CHANNEL = "in.gov.ap.pushkara/location"
        private const val VIDEO_CHANNEL = "in.gov.ap.pushkara/video_analyzer"
        private const val HIGH_ALERT_CHANNEL = "pushkara/high_alert"
        private const val ALERT_CHANNEL_ID = "pushkara_high_alert"
        private const val HIGH_ALERT_NOTIF_ID = 9110
        private const val ALARM_CAP_MS = 45_000L
        private const val REQ_LOCATION = 4091
        private const val REQ_NOTIFICATIONS = 4092
        private const val FRAME_W = 80
        private const val FRAME_H = 45
    }

    private var pendingLocationResult: MethodChannel.Result? = null
    private var pendingNotifResult: MethodChannel.Result? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    private var alarmPlayer: MediaPlayer? = null
    private val stopAlarmCapRunnable = Runnable { stopAlarmAndVibration() }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, LOCATION_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getCurrentPosition" -> {
                        if (pendingLocationResult != null) {
                            result.error("BUSY", "Location request already in progress.", null)
                            return@setMethodCallHandler
                        }
                        pendingLocationResult = result
                        requestLocationWithPermission()
                    }
                    "openExternalUrl" -> {
                        val url = call.argument<String>("url")
                        if (url.isNullOrBlank()) {
                            result.error("INVALID_URL", "URL is empty.", null)
                        } else {
                            try {
                                val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url))
                                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                startActivity(intent)
                                result.success(true)
                            } catch (e: Exception) {
                                result.error("OPEN_FAILED", e.message, null)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, VIDEO_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "analyzeVideo") {
                    val path = call.argument<String>("path")
                    if (path.isNullOrBlank()) {
                        result.success(mapOf("peopleCount" to 0, "uniquePeople" to 0, "maleCount" to 0, "femaleCount" to 0, "unknownGender" to 0))
                        return@setMethodCallHandler
                    }
                    Thread {
                        val count = analyzeVideoPeopleCount(path)
                        mainHandler.post {
                            result.success(
                                mapOf(
                                    "peopleCount" to count,
                                    "uniquePeople" to count,
                                    "maleCount" to 0,
                                    "femaleCount" to 0,
                                    "unknownGender" to count
                                )
                            )
                        }
                    }.start()
                } else {
                    result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, HIGH_ALERT_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "requestPermissions" -> {
                        requestHighAlertPermissions(result)
                    }
                    "openFullScreenIntentSettings" -> {
                        openFullScreenIntentSettings()
                        result.success(true)
                    }
                    "showHighAlert" -> {
                        val title = call.argument<String>("title") ?: "URGENT GHAT ALERT"
                        val body = call.argument<String>("body") ?: "Immediate response required."
                        val ghat = call.argument<String>("ghat") ?: ""
                        val playAlarm = call.argument<Boolean>("playAlarm") ?: true
                        val vibrate = call.argument<Boolean>("vibrate") ?: true
                        triggerNativeHighAlert(title, body, ghat, playAlarm, vibrate)
                        result.success(true)
                    }
                    "stopAlert" -> {
                        stopNativeHighAlert()
                        result.success(true)
                    }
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

    private fun requestLocationWithPermission() {
        if (!hasLocationPermission()) {
            ActivityCompat.requestPermissions(
                this,
                arrayOf(
                    Manifest.permission.ACCESS_FINE_LOCATION,
                    Manifest.permission.ACCESS_COARSE_LOCATION
                ),
                REQ_LOCATION
            )
            return
        }
        fetchCurrentLocation()
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_LOCATION) {
            if (hasLocationPermission()) {
                fetchCurrentLocation()
            } else {
                finishError(
                    "PERMISSION_DENIED",
                    "Location permission was denied. Allow location access in app settings."
                )
            }
        } else if (requestCode == REQ_NOTIFICATIONS) {
            val res = pendingNotifResult
            pendingNotifResult = null
            res?.success(currentHighAlertPermissionState())
        }
    }

    override fun onDestroy() {
        stopAlarmAndVibration()
        super.onDestroy()
    }

    private fun hasNotificationPermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.POST_NOTIFICATIONS
            ) == PackageManager.PERMISSION_GRANTED
        } else {
            true
        }
    }

    private fun canUseFullScreenIntentCompat(): Boolean {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return true
        return if (Build.VERSION.SDK_INT >= 34) {
            nm.canUseFullScreenIntent()
        } else {
            true
        }
    }

    private fun currentHighAlertPermissionState(): Map<String, Boolean> {
        return mapOf(
            "notifications" to hasNotificationPermission(),
            "fullScreenIntent" to canUseFullScreenIntentCompat()
        )
    }

    private fun requestHighAlertPermissions(result: MethodChannel.Result) {
        ensureHighAlertChannel()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU && !hasNotificationPermission()) {
            if (pendingNotifResult != null) {
                result.success(currentHighAlertPermissionState())
                return
            }
            pendingNotifResult = result
            ActivityCompat.requestPermissions(
                this,
                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                REQ_NOTIFICATIONS
            )
            return
        }
        result.success(currentHighAlertPermissionState())
    }

    private fun openFullScreenIntentSettings() {
        if (Build.VERSION.SDK_INT >= 34) {
            runCatching {
                val intent = Intent(
                    Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT,
                    Uri.parse("package:$packageName")
                )
                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(intent)
            }
        }
    }

    private fun ensureHighAlertChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
        val alarmUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
            ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
        val audioAttrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ALARM)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        val channel = NotificationChannel(
            ALERT_CHANNEL_ID,
            "Pushkara High-Alert Incidents",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "Urgent field incident alarms requiring immediate Team Lead acknowledgement."
            enableVibration(true)
            vibrationPattern = longArrayOf(0L, 600L, 250L, 600L, 250L, 800L)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            setBypassDnd(true)
            setSound(alarmUri, audioAttrs)
        }
        nm.createNotificationChannel(channel)
    }

    private fun triggerNativeHighAlert(
        title: String,
        body: String,
        ghat: String,
        playAlarm: Boolean,
        vibrate: Boolean
    ) {
        ensureHighAlertChannel()
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
        val launchIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_NEW_TASK
        }
        val pendingFlags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val pendingIntent = PendingIntent.getActivity(this, HIGH_ALERT_NOTIF_ID, launchIntent, pendingFlags)

        if (nm != null && hasNotificationPermission()) {
            val notifTitle = if (ghat.isNotBlank()) "URGENT • $ghat" else title
            val notifBody = if (ghat.isNotBlank()) "$title — $body" else body
            val builder = NotificationCompat.Builder(this, ALERT_CHANNEL_ID)
                .setSmallIcon(applicationInfo.icon)
                .setContentTitle(notifTitle)
                .setContentText(notifBody)
                .setStyle(NotificationCompat.BigTextStyle().bigText(notifBody))
                .setCategory(NotificationCompat.CATEGORY_ALARM)
                .setPriority(NotificationCompat.PRIORITY_MAX)
                .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
                .setOngoing(true)
                .setAutoCancel(false)
                .setContentIntent(pendingIntent)
                .setFullScreenIntent(pendingIntent, true)
                .setColor(Color.parseColor("#DC2626"))
            runCatching { nm.notify(HIGH_ALERT_NOTIF_ID, builder.build()) }
        }

        if (playAlarm) startAlarmSound()
        if (vibrate) startAlarmVibration()
        mainHandler.removeCallbacks(stopAlarmCapRunnable)
        mainHandler.postDelayed(stopAlarmCapRunnable, ALARM_CAP_MS)
    }

    private fun startAlarmSound() {
        stopAlarmSoundOnly()
        val alarmUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
            ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
            ?: return
        runCatching {
            val player = MediaPlayer()
            player.setDataSource(this, alarmUri)
            player.setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
            )
            player.isLooping = true
            player.prepare()
            player.start()
            alarmPlayer = player
        }
    }

    private fun stopAlarmSoundOnly() {
        val player = alarmPlayer
        alarmPlayer = null
        if (player != null) {
            runCatching {
                if (player.isPlaying) player.stop()
                player.reset()
                player.release()
            }
        }
    }

    private fun getVibratorCompat(): Vibrator? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val vm = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
            vm?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        }
    }

    private fun startAlarmVibration() {
        val vib = getVibratorCompat() ?: return
        if (!vib.hasVibrator()) return
        val pattern = longArrayOf(0L, 600L, 250L, 600L, 250L, 800L)
        runCatching {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                vib.vibrate(VibrationEffect.createWaveform(pattern, 0))
            } else {
                @Suppress("DEPRECATION")
                vib.vibrate(pattern, 0)
            }
        }
    }

    private fun stopAlarmAndVibration() {
        mainHandler.removeCallbacks(stopAlarmCapRunnable)
        stopAlarmSoundOnly()
        runCatching { getVibratorCompat()?.cancel() }
    }

    private fun stopNativeHighAlert() {
        stopAlarmAndVibration()
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
        runCatching { nm?.cancel(HIGH_ALERT_NOTIF_ID) }
    }

    @Suppress("MissingPermission")
    private fun fetchCurrentLocation() {
        val lm = getSystemService(Context.LOCATION_SERVICE) as? LocationManager
        if (lm == null) {
            finishError("UNAVAILABLE", "Location service is unavailable on this device.")
            return
        }

        val gpsEnabled = runCatching { lm.isProviderEnabled(LocationManager.GPS_PROVIDER) }.getOrDefault(false)
        val netEnabled = runCatching { lm.isProviderEnabled(LocationManager.NETWORK_PROVIDER) }.getOrDefault(false)
        if (!gpsEnabled && !netEnabled) {
            finishError("LOCATION_DISABLED", "Location services are turned off. Please enable GPS.")
            return
        }

        val lastBest = getBestLastKnownLocation(lm)
        if (lastBest != null && (System.currentTimeMillis() - lastBest.time) <= 30_000L) {
            finishLocation(lastBest)
            return
        }

        var completed = false
        var listener: LocationListener? = null
        val timeoutRunnable = Runnable {
            if (completed) return@Runnable
            completed = true
            listener?.let { runCatching { lm.removeUpdates(it) } }
            val fallback = getBestLastKnownLocation(lm)
            if (fallback != null) {
                finishLocation(fallback)
            } else {
                finishError("TIMEOUT", "Could not get your location. Please try again.")
            }
        }

        listener = object : LocationListener {
            override fun onLocationChanged(location: Location) {
                if (completed) return
                completed = true
                mainHandler.removeCallbacks(timeoutRunnable)
                runCatching { lm.removeUpdates(this) }
                finishLocation(location)
            }

            @Deprecated("Deprecated in Java")
            override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}
            override fun onProviderEnabled(provider: String) {}
            override fun onProviderDisabled(provider: String) {}
        }

        try {
            if (gpsEnabled) {
                lm.requestLocationUpdates(LocationManager.GPS_PROVIDER, 0L, 0f, listener, Looper.getMainLooper())
            }
            if (netEnabled) {
                lm.requestLocationUpdates(LocationManager.NETWORK_PROVIDER, 0L, 0f, listener, Looper.getMainLooper())
            }
            mainHandler.postDelayed(timeoutRunnable, 10_000L)
        } catch (e: Exception) {
            mainHandler.removeCallbacks(timeoutRunnable)
            listener.let { runCatching { lm.removeUpdates(it) } }
            if (lastBest != null) {
                finishLocation(lastBest)
            } else {
                finishError("UNAVAILABLE", e.message ?: "Your location is currently unavailable.")
            }
        }
    }

    @Suppress("MissingPermission")
    private fun getBestLastKnownLocation(lm: LocationManager): Location? {
        val providers = listOf(
            LocationManager.GPS_PROVIDER,
            LocationManager.NETWORK_PROVIDER,
            LocationManager.PASSIVE_PROVIDER
        )
        var best: Location? = null
        for (p in providers) {
            val loc = runCatching { lm.getLastKnownLocation(p) }.getOrNull() ?: continue
            if (best == null || loc.accuracy < best.accuracy) {
                best = loc
            }
        }
        return best
    }

    private fun finishLocation(location: Location) {
        val res = pendingLocationResult ?: return
        pendingLocationResult = null
        res.success(
            mapOf(
                "lat" to location.latitude,
                "lng" to location.longitude,
                "accuracy" to (if (location.hasAccuracy()) location.accuracy.toDouble() else 25.0)
            )
        )
    }

    private fun finishError(code: String, message: String) {
        val res = pendingLocationResult ?: return
        pendingLocationResult = null
        res.error(code, message, null)
    }

    private fun analyzeVideoPeopleCount(path: String): Int {
        val retriever = MediaMetadataRetriever()
        val frames = mutableListOf<IntArray>()
        try {
            retriever.setDataSource(path)
            val durStr = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
            val durationMs = durStr?.toLongOrNull() ?: 0L
            val samples = if (durationMs >= 2000L) 7 else if (durationMs > 0L) 4 else 1
            for (i in 0 until samples) {
                val frac = if (samples == 1) 0.25 else 0.1 + (0.8 * i) / (samples - 1)
                val timeUs = if (durationMs > 0L) (durationMs * frac * 1000.0).toLong() else 0L
                val rawBmp = retriever.getFrameAtTime(timeUs, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                    ?: continue
                val scaled = Bitmap.createScaledBitmap(rawBmp, FRAME_W, FRAME_H, true)
                if (scaled !== rawBmp) rawBmp.recycle()
                val pixels = IntArray(FRAME_W * FRAME_H)
                scaled.getPixels(pixels, 0, FRAME_W, 0, 0, FRAME_W, FRAME_H)
                scaled.recycle()

                val luma = IntArray(FRAME_W * FRAME_H)
                for (p in pixels.indices) {
                    val c = pixels[p]
                    luma[p] = (Color.red(c) * 77 + Color.green(c) * 150 + Color.blue(c) * 29) shr 8
                }
                frames.add(luma)
            }
        } catch (_: Exception) {
            return 0
        } finally {
            runCatching { retriever.release() }
        }

        if (frames.size < 2) return 0
        val counts = mutableListOf<Int>()
        for (i in 1 until frames.size) {
            val c = countForegroundBlobs(frames[i - 1], frames[i])
            if (c != null) counts.add(c)
        }
        if (counts.isEmpty()) return 0
        val positive = counts.filter { it > 0 }.sorted()
        return if (positive.isNotEmpty()) positive[positive.size / 2] else 0
    }

    private fun estimateGlobalShift(a: IntArray, b: IntArray): Pair<Int, Int> {
        var bestDx = 0
        var bestDy = 0
        var bestSad = Long.MAX_VALUE
        for (dy in -2..2) {
            for (dx in -2..2) {
                var sad = 0L
                var count = 0
                var y = 8
                while (y < FRAME_H - 8) {
                    val by = y + dy
                    var x = 12
                    while (x < FRAME_W - 12) {
                        val bx = x + dx
                        sad += abs(a[y * FRAME_W + x] - b[by * FRAME_W + bx])
                        count++
                        x += 2
                    }
                    y += 2
                }
                if (count > 0 && sad < bestSad) {
                    bestSad = sad
                    bestDx = dx
                    bestDy = dy
                }
            }
        }
        return Pair(bestDx, bestDy)
    }

    private fun countForegroundBlobs(a: IntArray, b: IntArray): Int? {
        val (dx, dy) = estimateGlobalShift(a, b)
        val diffs = IntArray(FRAME_W * FRAME_H)
        val hist = IntArray(256)
        var validPixels = 0

        for (y in 3 until FRAME_H - 3) {
            val by = y + dy
            if (by < 0 || by >= FRAME_H) continue
            for (x in 3 until FRAME_W - 3) {
                val bx = x + dx
                if (bx < 0 || bx >= FRAME_W) continue
                val d = abs(a[y * FRAME_W + x] - b[by * FRAME_W + bx]).coerceIn(0, 255)
                diffs[y * FRAME_W + x] = d
                hist[d]++
                validPixels++
            }
        }
        if (validPixels == 0) return 0

        var acc = 0
        var medianDiff = 0
        val half = validPixels / 2
        for (v in 0..255) {
            acc += hist[v]
            if (acc >= half) {
                medianDiff = v
                break
            }
        }

        val rawMask = BooleanArray(FRAME_W * FRAME_H)
        var changed = 0
        for (i in diffs.indices) {
            if (diffs[i] - medianDiff > 24) {
                rawMask[i] = true
                changed++
            }
        }
        if (changed > validPixels * 0.48) return null

        val mask = BooleanArray(FRAME_W * FRAME_H)
        for (y in 1 until FRAME_H - 1) {
            for (x in 1 until FRAME_W - 1) {
                val idx = y * FRAME_W + x
                var n = 0
                if (rawMask[idx - 1]) n++
                if (rawMask[idx + 1]) n++
                if (rawMask[idx - FRAME_W]) n++
                if (rawMask[idx + FRAME_W]) n++
                if (if (rawMask[idx]) n >= 1 else n >= 3) {
                    mask[idx] = true
                }
            }
        }

        val visited = BooleanArray(FRAME_W * FRAME_H)
        val queue = IntArray(FRAME_W * FRAME_H)
        var people = 0

        for (i in mask.indices) {
            if (!mask[i] || visited[i]) continue
            var head = 0
            var tail = 0
            queue[tail++] = i
            visited[i] = true

            var area = 0
            var minX = FRAME_W
            var maxX = 0
            var minY = FRAME_H
            var maxY = 0

            while (head < tail) {
                val curr = queue[head++]
                val cx = curr % FRAME_W
                val cy = curr / FRAME_W
                area++
                if (cx < minX) minX = cx
                if (cx > maxX) maxX = cx
                if (cy < minY) minY = cy
                if (cy > maxY) maxY = cy

                if (cx > 0 && mask[curr - 1] && !visited[curr - 1]) {
                    visited[curr - 1] = true
                    queue[tail++] = curr - 1
                }
                if (cx + 1 < FRAME_W && mask[curr + 1] && !visited[curr + 1]) {
                    visited[curr + 1] = true
                    queue[tail++] = curr + 1
                }
                if (cy > 0 && mask[curr - FRAME_W] && !visited[curr - FRAME_W]) {
                    visited[curr - FRAME_W] = true
                    queue[tail++] = curr - FRAME_W
                }
                if (cy + 1 < FRAME_H && mask[curr + FRAME_W] && !visited[curr + FRAME_W]) {
                    visited[curr + FRAME_W] = true
                    queue[tail++] = curr + FRAME_W
                }
            }

            if (area in 10..2200) {
                val boxW = maxX - minX + 1
                val boxH = maxY - minY + 1
                if (boxH >= 3 && boxW >= 2) {
                    val est = if (boxW > 34 && area > 340) {
                        min(4, max(1, (boxW / 24.0).roundToInt()))
                    } else {
                        1
                    }
                    people += est
                }
            }
        }

        return min(people, 60)
    }
}
