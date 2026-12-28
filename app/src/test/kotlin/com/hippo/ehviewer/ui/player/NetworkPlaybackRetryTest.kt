package com.hippo.ehviewer.ui.player

import androidx.media3.common.PlaybackException
import com.hippo.ehviewer.library.RemoteRangeNotSupportedException
import com.hippo.ehviewer.webdav.MediaServerHttpError
import java.io.FileNotFoundException
import java.io.IOException
import java.net.SocketTimeoutException
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class NetworkPlaybackRetryTest {
    @Test
    fun mediaServerErrorsUseDedicatedFallbackInsteadOfNetworkRetry() {
        for (status in listOf(401, 404, 500, 503, 599)) {
            val error = IOException(MediaServerHttpError(status))
            assertFalse(retryableNetworkFailure(PlaybackException.ERROR_CODE_IO_UNSPECIFIED, error))
            org.junit.Assert.assertEquals(status.takeIf { it >= 500 }, playbackServerError(error))
        }
    }

    @Test
    fun http5xxClassificationIncludesWrappedResponsesAndRejectsOtherStatuses() {
        for (status in listOf(400, 401, 404, 499, 500, 503, 599, 600)) {
            // Classification never reads DataSpec. Avoid Android Uri construction on the host JVM.
            val response = androidx.media3.datasource.HttpDataSource.InvalidResponseCodeException::class.java
                .constructors.single { it.parameterCount == 6 }
                .newInstance(status, null, null, emptyMap<String, List<String>>(), null, byteArrayOf()) as Throwable
            org.junit.Assert.assertEquals(status.takeIf { it in 500..599 }, playbackServerError(IOException(response)))
        }
        org.junit.Assert.assertNull(playbackServerError(IOException("not HTTP")))
    }

    @Test
    fun retriesDroppedConnectionsAndGenericStreamReadErrors() {
        assertTrue(retryableNetworkFailure(PlaybackException.ERROR_CODE_IO_UNSPECIFIED, IOException("readAt failed")))
        assertTrue(retryableNetworkFailure(PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_TIMEOUT, SocketTimeoutException()))
        assertTrue(retryableNetworkFailure(PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_FAILED, null))
    }

    @Test
    fun rejectsPermanentErrorsEvenWhenWrapped() {
        for (cause in listOf(FileNotFoundException(), RemoteRangeNotSupportedException(), SecurityException())) {
            assertFalse(retryableNetworkFailure(PlaybackException.ERROR_CODE_IO_UNSPECIFIED, IOException(cause)))
        }
        assertFalse(retryableNetworkFailure(PlaybackException.ERROR_CODE_DECODING_FAILED, null))
        assertFalse(retryableNetworkFailure(PlaybackException.ERROR_CODE_IO_NO_PERMISSION, null))
    }
}
