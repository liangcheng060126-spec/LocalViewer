package com.hippo.ehviewer.ui.reader

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import com.hippo.ehviewer.Settings
import eu.kanade.tachiyomi.ui.reader.viewer.NavigationRegions
import me.saket.telephoto.zoomable.DoubleClickToZoomListener
import me.saket.telephoto.zoomable.ZoomableState

/** Legacy listener kept for callers outside the immediate-tap readers. Never changes documents. */
@Suppress("UNUSED_PARAMETER")
fun doubleTapAction(
    isRtl: Boolean,
    getViewportSize: () -> Size,
    getNavigator: () -> NavigationRegions,
    onPrevFolder: () -> Unit,
    onNextFolder: () -> Unit,
    onBack: () -> Unit = {},
): DoubleClickToZoomListener = DoubleTapZoom

/** Default zoom-only listener (no folder navigation). */
object DoubleTapZoom : DoubleClickToZoomListener {
    override suspend fun onDoubleClick(state: ZoomableState, centroid: Offset) {
        if (!Settings.doubleTapToZoom.value) return
        val zoomFraction = state.zoomFraction ?: return
        if (zoomFraction > 0.05f) {
            state.resetZoom()
        } else {
            state.zoomTo(
                zoomFactor = state.contentTransformation.scaleMetadata.initialScale.scaleX * 2f,
                centroid = centroid,
            )
        }
    }
}
