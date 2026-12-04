package com.hongguo.android

import android.graphics.ImageFormat
import android.media.ImageReader
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import androidx.annotation.OptIn
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.preload.DefaultPreloadManager
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.nio.file.Files
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

@RunWith(AndroidJUnit4::class)
@OptIn(UnstableApi::class)
class LocalMediaQueueTest {
    @Test
    fun comparesPlaylistAndManagedPreloadingWithTheSameLocalClips() {
        repeat(5) { iteration ->
            // Alternate order to reduce the effect of the first player initialization.
            val firstManaged = iteration % 2 != 0
            playQueue(managed = firstManaged, iteration = iteration + 1)
            playQueue(managed = !firstManaged, iteration = iteration + 1)
        }
    }

    private fun playQueue(managed: Boolean, iteration: Int) {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val context = instrumentation.targetContext
        val directory = Files.createTempDirectory(context.cacheDir.toPath(), "kiwi-media-").toFile()
        val finished = CountDownLatch(1)
        var player: ExoPlayer? = null
        var reader: ImageReader? = null
        var preloadManager: DefaultPreloadManager? = null
        var prepareNs = 0L
        var firstFrameNs = 0L
        var transitionNs = 0L
        var rebufferEvents = 0
        val automaticTransitions = mutableListOf<String>()
        var playbackError: PlaybackException? = null
        try {
            val items = listOf("blue", "red").map { color ->
                val file = directory.resolve("$color.mp4")
                instrumentation.context.assets.open("kiwi/$color.mp4").use { input ->
                    file.outputStream().use { output -> input.copyTo(output) }
                }
                MediaItem.Builder().setUri(Uri.fromFile(file)).setMediaId(color).build()
            }
            instrumentation.runOnMainSync {
                val output = ImageReader.newInstance(160, 96, ImageFormat.PRIVATE, 3)
                reader = output
                output.setOnImageAvailableListener(
                    { source -> source.acquireLatestImage()?.close() },
                    Handler(Looper.getMainLooper()),
                )
                val active = if (managed) {
                    val builder = DefaultPreloadManager.Builder(context) { index ->
                        if (index == 1) DefaultPreloadManager.PreloadStatus.specifiedRangeLoaded(3_000L) else null
                    }
                    val manager = builder.build()
                    preloadManager = manager
                    builder.buildExoPlayer().also { player = it }
                } else {
                    ExoPlayer.Builder(context).build().also {
                        player = it
                        it.setPreloadConfiguration(ExoPlayer.PreloadConfiguration(3_000_000L))
                    }
                }
                active.setVideoSurface(output.surface)
                active.addListener(object : Player.Listener {
                    override fun onRenderedFirstFrame() {
                        if (firstFrameNs == 0L) firstFrameNs = SystemClock.elapsedRealtimeNanos()
                    }

                    override fun onMediaItemTransition(item: MediaItem?, reason: Int) {
                        if (reason == Player.MEDIA_ITEM_TRANSITION_REASON_AUTO && item != null) {
                            automaticTransitions.add(item.mediaId)
                            transitionNs = SystemClock.elapsedRealtimeNanos()
                        }
                    }

                    override fun onPlaybackStateChanged(state: Int) {
                        if (state == Player.STATE_BUFFERING && firstFrameNs != 0L) rebufferEvents++
                        if (state == Player.STATE_ENDED) finished.countDown()
                    }

                    override fun onPlayerError(error: PlaybackException) {
                        playbackError = error
                        finished.countDown()
                    }
                })
                val manager = preloadManager
                if (manager == null) {
                    active.setMediaItems(items)
                } else {
                    val next = items[1]
                    manager.add(next, 1)
                    manager.setCurrentPlayingIndex(0)
                    manager.invalidate()
                    active.setMediaItem(items[0])
                    active.addMediaSource(checkNotNull(manager.getMediaSource(next)))
                }
                prepareNs = SystemClock.elapsedRealtimeNanos()
                active.prepare()
                active.play()
            }
            assertTrue("Local playback timed out", finished.await(20, TimeUnit.SECONDS))
            playbackError?.let { throw AssertionError("Local playback failed", it) }
            assertTrue("ExoPlayer did not render a frame", firstFrameNs >= prepareNs && prepareNs > 0)
            assertEquals(listOf("red"), automaticTransitions)
            assertTrue("Transition timestamp missing", transitionNs >= firstFrameNs)
            Log.i("KiwiQueueExperiment",
                "iteration=$iteration managed=$managed firstFrameNs=${firstFrameNs - prepareNs} " +
                    "automaticTransitionEventNs=${transitionNs - prepareNs} rebufferEvents=$rebufferEvents")
        } finally {
            try {
                instrumentation.runOnMainSync {
                    try {
                        player?.release()
                    } finally {
                        try {
                            preloadManager?.release()
                        } finally {
                            reader?.close()
                        }
                    }
                }
            } finally {
                directory.deleteRecursively()
            }
        }
    }
}
