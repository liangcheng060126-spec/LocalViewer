package com.hippo.ehviewer.updater

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ReleaseVersionTest {
    @Test fun publishedOlderReleaseDoesNotDowngradeUnpublishedBuild() {
        assertFalse(isNewerRelease("1.14.17.1", "1.14.19.1"))
        assertFalse(isNewerRelease("1.14.19", "1.14.19.1"))
        assertFalse(isNewerRelease("1.14.19.1", "1.14.19.1"))
        assertFalse(isNewerRelease("v1.14.19.1", "1.14.19.1-SNAPSHOT"))
    }
    @Test fun completeNumericVersionOrdersPatchAndUpstreamUpdates() {
        assertTrue(isNewerRelease("v1.14.19.2", "1.14.19.1"))
        assertTrue(isNewerRelease("1.14.19.10", "1.14.19.2"))
        assertTrue(isNewerRelease("1.14.20.1", "1.14.19.10"))
        assertFalse(isNewerRelease("1.14.19.1.0", "1.14.19.1"))
    }
    @Test fun unexpectedTagsAreIgnored() {
        assertFalse(isNewerRelease("1.15.0-beta", "1.14.19.1"))
        assertFalse(isNewerRelease("latest", "1.14.19.1"))
        assertFalse(isNewerRelease("99999999999999999999999.1", "1.14.19.1"))
    }
    @Test fun customAssetSelectsExactPackageFamilyAndAbi() {
        assertTrue(matchesCustomReleaseAsset("LocalViewer-1.14.19.1-arm64-v8a.apk", "arm64-v8a"))
        assertFalse(matchesCustomReleaseAsset("LocalViewer-1.14.19-default-arm64-v8a.apk", "arm64-v8a"))
        assertFalse(matchesCustomReleaseAsset("LocalViewer-1.14.19.1-arm64-v8a.apk", "x86_64"))
        assertFalse(matchesCustomReleaseAsset("LocalViewer-1.14.19.1-arm64-v8a.zip", "arm64-v8a"))
    }
    @Test fun customAssetMustBelongToTheAnnouncedRelease() {
        assertTrue(matchesCustomReleaseAsset("LocalViewer-1.14.25.2-arm64-v8a.apk", "arm64-v8a", "v1.14.25.2"))
        assertFalse(matchesCustomReleaseAsset("LocalViewer-1.14.25.1-arm64-v8a.apk", "arm64-v8a", "1.14.25.2"))
        assertFalse(matchesCustomReleaseAsset("LocalViewer-1.14.25.2-default-arm64-v8a.apk", "arm64-v8a", "1.14.25.2"))
        assertFalse(matchesCustomReleaseAsset("LocalViewer-1.14.25.2-arm64-v8a.apk", "arm64-v8a", "1.14.25.2-SNAPSHOT"))
    }
}
