package com.hippo.ehviewer.ui.reader

import androidx.compose.foundation.gestures.scrollBy
import androidx.compose.foundation.layout.fillMaxSize
import eu.kanade.tachiyomi.ui.reader.viewer.getAction
import eu.kanade.tachiyomi.ui.reader.viewer.ViewerNavigation.NavigationRegion
import androidx.compose.foundation.pager.PagerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import com.hippo.ehviewer.Settings
import com.hippo.ehviewer.collectAsState
import com.hippo.ehviewer.gallery.Page
import com.hippo.ehviewer.gallery.ReaderSession
import eu.kanade.tachiyomi.ui.reader.setting.ReadingModeType
import eu.kanade.tachiyomi.ui.reader.setting.ReadingModeType.CONTINUOUS_VERTICAL
import eu.kanade.tachiyomi.ui.reader.setting.ReadingModeType.RIGHT_TO_LEFT
import eu.kanade.tachiyomi.ui.reader.setting.ReadingModeType.VERTICAL
import eu.kanade.tachiyomi.ui.reader.setting.TappingInvertMode
import eu.kanade.tachiyomi.ui.reader.viewer.ViewerNavigation

@Composable
fun GalleryPager(
    type: ReadingModeType,
    pagerState: PagerState,
    webtoonStripState: WebtoonStripState,
    pageLoader: ReaderSession,
    showNavigationOverlay: Boolean,
    onNavigationModeChange: () -> Unit,
    onSelectPage: (Page) -> Unit,
    onMenuRegionClick: () -> Unit,
    onPrevFolder: () -> Unit = {},
    onNextFolder: () -> Unit = {},
    onBack: () -> Unit = {},
    onAutoTurnStart: () -> Unit = {},
    /** Landscape dual pref active (pref + landscape) for paged modes. */
    dualActive: Boolean = false,
    /** Horizontal strip active for webtoon modes (Strip mode or landscape horizontal strip). */
    webtoonHorizontal: Boolean = false,
    /** Horizontal strip scroll direction: true = RTL, false = LTR. */
    webtoonRtl: Boolean = true,
    /** Landscape dual-page vertical active for webtoon modes. */
    webtoonDual: Boolean = false,
    /** First page is a persisted landscape cover (solo slot). */
    landscapeCover: Boolean = false,
    modifier: Modifier = Modifier,
    slideshowAutoScroll: SlideshowAutoScrollState? = null,
) {
    val isPagerType = !ReadingModeType.isWebtoon(type)
    val tapPolicy = readerTapPolicy()
    val pressHoldZoom by Settings.pressHoldZoom.collectAsState()
    val pagerDual = isPagerDual(dualActive, type)
    val pagerNavigation by Settings.readerPagerNav.collectAsState()
    val pagerInvertMode by Settings.readerPagerNavInverted.collectAsState()
    val webtoonNavigation by Settings.readerWebtoonNav.collectAsState()
    val webtoonInvertMode by Settings.readerWebtoonNavInverted.collectAsState()
    val navigationType = if (isPagerType) pagerNavigation else webtoonNavigation
    val navigation = remember(navigationType, type) {
        ViewerNavigation.fromPreference(navigationType, ReadingModeType.isVertical(type))
    }
    val invertMode = if (isPagerType) pagerInvertMode else webtoonInvertMode
    val regions = remember(navigation, invertMode) {
        navigation.regions(TappingInvertMode.entries[invertMode])
    }
    val navigator by rememberUpdatedState(regions)
    // Tap-zone hint: only when viewer-nav / invert prefs change — not when reading mode
    // alone rebuilds [navigation] (LTR ↔ vertical ↔ webtoon was flashing the overlay).
    val onNavModeChange by rememberUpdatedState(onNavigationModeChange)
    var skipPagerNavHint by remember { mutableStateOf(true) }
    var skipWebtoonNavHint by remember { mutableStateOf(true) }
    LaunchedEffect(pagerNavigation, pagerInvertMode) {
        if (skipPagerNavHint) {
            skipPagerNavHint = false
            return@LaunchedEffect
        }
        if (isPagerType) onNavModeChange()
    }
    LaunchedEffect(webtoonNavigation, webtoonInvertMode) {
        if (skipWebtoonNavHint) {
            skipWebtoonNavHint = false
            return@LaunchedEffect
        }
        if (!isPagerType) onNavModeChange()
    }
    ReaderAutoTurnHost(
        modifier = modifier,
        enabled = pressHoldZoom <= 0,
        documentKey = pageLoader,
        onStart = onAutoTurnStart,
        allowModeSwitch = true,
        defaultMode = if (isPagerType) ReaderAutoTurnMode.Page else ReaderAutoTurnMode.Scroll,
        modePreference = Settings.imageAutoTurnMode,
        forwardAt = { point ->
            when (navigator.getAction(point)) {
                NavigationRegion.PREV -> false
                NavigationRegion.LEFT -> type == RIGHT_TO_LEFT || (webtoonHorizontal && webtoonRtl)
                NavigationRegion.RIGHT -> type != RIGHT_TO_LEFT && !(webtoonHorizontal && webtoonRtl)
                else -> true
            }
        },
        onTurn = { forward ->
            val step = if (forward) 1 else -1
            if (isPagerType) {
                val target = pagerState.currentPage + step
                if (target in 0 until pagerState.pageCount) {
                    pagerState.scrollToPage(target)
                    true
                } else false
            } else {
                val index = webtoonStripState.firstVisibleItemIndex
                val offset = webtoonStripState.firstVisibleItemScrollOffset
                val target = index + step
                if (target in 0 until webtoonStripState.layoutInfo.totalItemsCount) {
                    webtoonStripState.scrollToItem(target)
                    webtoonStripState.firstVisibleItemIndex != index || webtoonStripState.firstVisibleItemScrollOffset != offset
                } else false
            }
        },
        onContinuousScroll = { forward, rate, dt ->
            val fraction = 0.9f * rate * dt * if (forward) 1f else -1f
            if (isPagerType) {
                val canScroll = if (forward) pagerState.canScrollForward else pagerState.canScrollBackward
                if (canScroll) pagerState.scrollBy(pagerState.layoutInfo.pageSize * fraction)
                canScroll
            } else {
                val canScroll = if (forward) webtoonStripState.canScrollForward else webtoonStripState.canScrollBackward
                if (canScroll) {
                    val viewport = webtoonStripState.layoutInfo.viewportSize
                    val size = if (webtoonHorizontal) viewport.width else viewport.height
                    webtoonStripState.scrollBy(size * fraction)
                }
                canScroll
            }
        },
        onPageActions = {
            val index = if (!isPagerType) (if (webtoonDual) dualFirstPageIndex(webtoonStripState.firstVisibleItemIndex, landscapeCover) else webtoonStripState.firstVisibleItemIndex) else if (pagerDual) {
                dualFirstPageIndex(pagerState.currentPage, landscapeCover)
            } else pagerState.currentPage
            pageLoader.pages.getOrNull(index)?.let(onSelectPage)
        },
    ) {
        val childTapPolicy = if (LocalReaderAutoTurnActive.current) {
            ReaderTapPolicy(Settings.DOUBLE_TAP_OFF, false)
        } else {
            tapPolicy
        }
        if (isPagerType) {
            PagerViewer(
                tapPolicy = childTapPolicy,
                pagerState = pagerState,
                isRtl = type == RIGHT_TO_LEFT,
                isVertical = type == VERTICAL,
                pageLoader = pageLoader,
                slideshowAutoScroll = slideshowAutoScroll,
                navigator = { navigator },
                onSelectPage = onSelectPage,
                onMenuRegionClick = onMenuRegionClick,
                onPrevFolder = onPrevFolder,
                onNextFolder = onNextFolder,
                onBack = onBack,
                dualPage = pagerDual,
                landscapeCover = landscapeCover,
                modifier = Modifier.fillMaxSize().readerMouseWheelPages { forward ->
                    if (forward) pagerState.moveToNext() else pagerState.moveToPrevious()
                },
            )
        } else {
            WebtoonViewer(
                tapPolicy = childTapPolicy,
                stripState = webtoonStripState,
                withGaps = type == CONTINUOUS_VERTICAL,
                pageLoader = pageLoader,
                navigator = { navigator },
                onSelectPage = onSelectPage,
                onMenuRegionClick = onMenuRegionClick,
                onPrevFolder = onPrevFolder,
                onNextFolder = onNextFolder,
                onBack = onBack,
                horizontal = webtoonHorizontal,
                horizontalRtl = webtoonRtl,
                dualPage = webtoonDual,
                landscapeCover = landscapeCover,
                modifier = Modifier.fillMaxSize().readerMouseWheelList(webtoonStripState),
            )
        }
        NavigationOverlay(showNavigationOverlay, regions, modifier = Modifier.fillMaxSize())
        // Paged modes only (LTR / RTL / vertical page) — not webtoon / continuous.
        // Drawn above content + nav hint so the flash fully covers the reader surface.
        if (isPagerType) {
            EInkRefreshOverlay(pagerState = pagerState)
        }
    }
}
