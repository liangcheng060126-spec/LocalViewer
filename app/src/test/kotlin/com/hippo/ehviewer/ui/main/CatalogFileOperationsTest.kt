package com.hippo.ehviewer.ui.main

import com.ehviewer.core.database.model.WebDavSourceEntity
import com.hippo.ehviewer.library.ExplorerWindows
import com.hippo.ehviewer.library.TransferLocation
import com.hippo.ehviewer.webdav.fileOperationsWritable
import org.junit.Assert.*
import org.junit.Test

class CatalogFileOperationsTest {
    private fun source(marker: String) = WebDavSourceEntity(
        id = 7, displayName = "QA", baseUrl = "https://catalog.test/" + marker, addedAt = 0,
    )

    private fun actions(marker: String, kind: BrowseOverflowKind = BrowseOverflowKind.Common) = BrowseOverflowActions(
        kind = kind,
        fileOperationsWritable = source(marker).fileOperationsWritable,
        uploadSource = TransferLocation(ExplorerWindows.Kind.WebDav, 7, "book.cbz"),
        onSaveAs = {}, onRead = {}, onUnsupported = {}, selectKey = marker.ifEmpty { "dav" },
    )

    @Test
    fun ordinaryWebDavKeepsMutationAndReadCapabilities() {
        val actions = actions("")
        assertTrue(actions.fileOperationsWritable)
        assertEquals(actions.uploadSource, actions.fileMutationSource)
        assertEquals(actions.uploadSource, actions.toPick()!!.fileMutationSource)
    }

    @Test
    fun allFiveCatalogsDenyMutationForFilesGalleriesAndArchivesWithoutLosingExports() {
        for (marker in listOf("#opds", "#plex", "#emby", "#jellyfin", "#navidrome")) {
            for (kind in BrowseOverflowKind.entries) {
                val actions = actions(marker, kind)
                assertFalse(marker, actions.fileOperationsWritable)
                assertNull(actions.fileMutationSource)
                assertNotNull(actions.uploadSource)
                assertNotNull(actions.onSaveAs)
                assertNotNull(actions.onRead)
                val pick = actions.toPick()!!
                assertFalse(pick.fileOperationsWritable)
                assertNull(pick.fileMutationSource)
                assertEquals(actions.uploadSource, pick.transferFile()!!.source)
            }
        }
    }

    @Test
    fun explicitRemovalSourceCannotBypassCatalogRestriction() {
        val archive = actions("#opds", BrowseOverflowKind.Gallery).copy(
            removalSource = TransferLocation(ExplorerWindows.Kind.WebDav, 7, "book.cbz/."),
        )
        assertNull(archive.fileMutationSource)
        assertNull(archive.toPick()!!.fileMutationSource)
        assertNotNull(archive.toPick()!!.transferFile())
    }

    @Test
    fun mixedSelectionOnlyMutatesWritableItemsAndExportsAllItems() {
        val picks = listOf("", "#opds", "#plex", "#emby", "#jellyfin", "#navidrome")
            .map { actions(it).toPick()!! }
        assertEquals(listOf("dav"), picks.filter { it.fileMutationSource != null }.map { it.key })
        assertEquals(6, picks.mapNotNull { it.transferFile() }.size)
        assertTrue(picks.drop(1).none { it.fileMutationSource != null })
    }
}
