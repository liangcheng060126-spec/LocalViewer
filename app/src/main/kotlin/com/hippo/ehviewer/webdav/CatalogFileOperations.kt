package com.hippo.ehviewer.webdav

import com.ehviewer.core.database.model.WebDavSourceEntity

/** Read/download/export support does not imply write support for catalog entries. */
internal val WebDavSourceEntity.fileOperationsWritable get() = !isCatalog
