package com.ebooks.ebooks

import android.view.MotionEvent
import android.view.ViewConfiguration
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.math.abs

// FlutterFragmentActivity, not FlutterActivity: required by flutter_readium
// (its Readium navigator view crashes under FlutterActivity).
class MainActivity : FlutterFragmentActivity() {
    /** Set while the paginated Readium reader is open. */
    private var guardPageSwipes = false
    private var downX = 0f
    private var downY = 0f

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ebooks/swipe_guard")
            .setMethodCallHandler { call, result ->
                if (call.method == "set") {
                    guardPageSwipes = call.arguments as? Boolean ?: false
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
    }

    // Readium's web view turns the page on even a short flick and offers no
    // threshold, so a short sideways swipe is delivered as cancelled instead
    // of lifted: the page snaps back. Taps and long swipes pass unchanged.
    override fun dispatchTouchEvent(event: MotionEvent): Boolean {
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                downX = event.x
                downY = event.y
            }
            MotionEvent.ACTION_UP -> {
                val dx = abs(event.x - downX)
                val short = dx > ViewConfiguration.get(this).scaledTouchSlop &&
                    dx < window.decorView.width * MIN_TURN_FRACTION
                if (guardPageSwipes && short && dx > abs(event.y - downY)) {
                    val cancel = MotionEvent.obtain(event)
                    cancel.action = MotionEvent.ACTION_CANCEL
                    val handled = super.dispatchTouchEvent(cancel)
                    cancel.recycle()
                    return handled
                }
            }
        }
        return super.dispatchTouchEvent(event)
    }

    private companion object {
        // Keep in step with the Dart page folds' commit distance.
        const val MIN_TURN_FRACTION = 0.25f
    }
}
