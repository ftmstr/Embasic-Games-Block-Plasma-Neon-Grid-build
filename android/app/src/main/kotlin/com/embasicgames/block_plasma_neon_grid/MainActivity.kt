package com.embasicgames.block_plasma_neon_grid

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors
import kotlin.math.PI
import kotlin.math.exp
import kotlin.math.sin

class MainActivity : FlutterActivity() {
    private val storageChannel =
        "com.embasicgames.block_plasma_neon_grid/storage"
    private val audioChannel =
        "com.embasicgames.block_plasma_neon_grid/audio"
    private val audioExecutor = Executors.newSingleThreadExecutor()
    private val trackLock = Any()
    private var activeTrack: AudioTrack? = null
    @Volatile
    private var destroyed = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            storageChannel
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "appFilesDir" -> result.success(filesDir.absolutePath)
                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            audioChannel
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "playEffect" -> {
                    val event = call.argument<String>("event") ?: "place"
                    val combo = call.argument<Int>("combo") ?: 0
                    playProceduralTone(event, combo)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun playProceduralTone(event: String, combo: Int) {
        if (destroyed || audioExecutor.isShutdown) return
        try {
            audioExecutor.execute {
                if (destroyed) return@execute
                try {
                    val samples = synthesizeSamples(event, combo)
                    val attributes = AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_GAME)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build()
                    val format = AudioFormat.Builder()
                        .setSampleRate(SAMPLE_RATE)
                        .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                        .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                        .build()
                    val track = AudioTrack(
                        attributes,
                        format,
                        samples.size * 2,
                        AudioTrack.MODE_STATIC,
                        AudioManager.AUDIO_SESSION_ID_GENERATE
                    )
                    if (track.state != AudioTrack.STATE_INITIALIZED) {
                        track.release()
                        return@execute
                    }
                    track.write(samples, 0, samples.size)
                    track.setNotificationMarkerPosition(samples.size)
                    track.setPlaybackPositionUpdateListener(
                        object : AudioTrack.OnPlaybackPositionUpdateListener {
                            override fun onMarkerReached(finished: AudioTrack?) {
                                synchronized(trackLock) {
                                    if (activeTrack === finished) {
                                        releaseActiveTrackLocked()
                                    }
                                }
                            }

                            override fun onPeriodicNotification(track: AudioTrack?) {}
                        }
                    )
                    synchronized(trackLock) {
                        if (destroyed) {
                            track.release()
                            return@execute
                        }
                        releaseActiveTrackLocked()
                        track.play()
                        activeTrack = track
                    }
                } catch (_: Throwable) {
                    // Headless or restricted audio hosts must never crash gameplay.
                }
            }
        } catch (_: Throwable) {
            // Ignore task rejection during teardown.
        }
    }

    private fun releaseActiveTrackLocked() {
        val current = activeTrack ?: return
        activeTrack = null
        try {
            if (current.playState == AudioTrack.PLAYSTATE_PLAYING) {
                current.stop()
            }
        } catch (_: Throwable) {
        }
        try {
            current.release()
        } catch (_: Throwable) {
        }
    }

    private fun synthesizeSamples(event: String, combo: Int): ShortArray {
        val durationMs = when (event) {
            "lineClear" -> 180
            "combo" -> 210
            "invalid" -> 70
            "gameOver" -> 280
            else -> 55
        }
        val count = (SAMPLE_RATE * durationMs) / 1000
        val out = ShortArray(count)
        val comboBoost = (combo.coerceIn(1, 6) - 1) * 35.0
        for (i in 0 until count) {
            val t = i.toDouble() / SAMPLE_RATE
            val progress = i.toDouble() / count
            val attack = (i / (SAMPLE_RATE * 0.005)).coerceIn(0.0, 1.0)
            val env = attack * exp(-5.2 * progress)
            val wave = when (event) {
                "lineClear" -> {
                    0.55 * sin(2.0 * PI * 523.25 * t) +
                        0.30 * sin(2.0 * PI * 783.99 * t) +
                        0.15 * sin(2.0 * PI * 1046.50 * t)
                }
                "combo" -> {
                    val base = 587.33 + comboBoost
                    0.55 * sin(2.0 * PI * base * t) +
                        0.30 * sin(2.0 * PI * (base * 1.5) * t) +
                        0.15 * sin(2.0 * PI * (base * 2.0) * t)
                }
                "invalid" -> {
                    val freq = 190.0 - 60.0 * progress
                    sin(2.0 * PI * freq * t)
                }
                "gameOver" -> {
                    val freq = when {
                        progress < 0.33 -> 392.0
                        progress < 0.66 -> 293.66
                        else -> 220.0
                    }
                    sin(2.0 * PI * freq * t)
                }
                else -> {
                    val freq = 440.0 + 120.0 * progress
                    sin(2.0 * PI * freq * t)
                }
            }
            val scaled = (wave * env * 0.28 * Short.MAX_VALUE).toInt()
            out[i] = scaled.coerceIn(Short.MIN_VALUE.toInt(), Short.MAX_VALUE.toInt()).toShort()
        }
        return out
    }

    override fun onDestroy() {
        destroyed = true
        synchronized(trackLock) {
            releaseActiveTrackLocked()
        }
        audioExecutor.shutdownNow()
        super.onDestroy()
    }

    companion object {
        private const val SAMPLE_RATE = 22050
    }
}
