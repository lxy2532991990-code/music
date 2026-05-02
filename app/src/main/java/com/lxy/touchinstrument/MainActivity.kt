package com.lxy.touchinstrument

import android.os.Bundle
import android.util.Log
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import com.lxy.touchinstrument.audio.OboeAudioEngine
import com.lxy.touchinstrument.ui.InstrumentScreen
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        hideSystemBars()

        setContent {
            val context = LocalContext.current
            val audioEngine = remember { OboeAudioEngine() }
            var isReady by remember { mutableStateOf(false) }

            LaunchedEffect(Unit) {
                runCatching {
                    val bytes = withContext(Dispatchers.IO) {
                        context.assets.open(SOUND_FONT_ASSET).use { it.readBytes() }
                    }
                    audioEngine.loadSoundFont(bytes)
                }.onSuccess {
                    isReady = true
                }.onFailure { error ->
                    Log.e(TAG, "Failed to load $SOUND_FONT_ASSET from assets", error)
                }
            }

            DisposableEffect(Unit) {
                onDispose { audioEngine.release() }
            }

            InstrumentScreen(audioEngine = audioEngine, isReady = isReady)
        }
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) hideSystemBars()
    }

    private fun hideSystemBars() {
        WindowCompat.getInsetsController(window, window.decorView).apply {
            systemBarsBehavior = WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
            hide(WindowInsetsCompat.Type.systemBars())
        }
    }

    private companion object {
        const val TAG = "MainActivity"
        const val SOUND_FONT_ASSET = "piano.sf2"
    }
}
