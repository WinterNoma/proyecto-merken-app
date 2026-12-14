package com.pulsys.app

import android.content.ContentResolver
import android.net.Uri
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import java.io.OutputStream
import java.util.UUID

internal class ReportCopyDirectory(
    private val resolver: ContentResolver,
    private val tree: Uri,
) : ReportCopyPublication<ReportCopyDirectory.OwnedDocument> {
    private val authority = checkNotNull(tree.authority)
    private val treeId = DocumentsContract.getTreeDocumentId(tree)
    private val parent = DocumentsContract.buildDocumentUriUsingTree(tree, treeId)

    init {
        check(tree == DocumentsContract.buildTreeDocumentUri(authority, treeId))
    }

    override fun createTemporary(): OwnedDocument {
        val name = ReportCopyName(".pulsys-export-${UUID.randomUUID()}.partial", temporary = true)
        val uri = checkNotNull(
            DocumentsContract.createDocument(resolver, parent, "application/octet-stream", name.requested),
        )
        return OwnedDocument(uri, name)
    }

    override fun openTemporary(temporary: OwnedDocument): OutputStream {
        val metadata = metadata(temporary)
        val required = Document.FLAG_SUPPORTS_WRITE or Document.FLAG_SUPPORTS_RENAME or
            Document.FLAG_SUPPORTS_DELETE
        check(metadata.flags and required == required)
        check(!metadata.displayName.endsWith(".json", ignoreCase = true))
        return checkNotNull(resolver.openOutputStream(temporary.uri, "wt"))
    }

    override fun renameForPublication(temporary: OwnedDocument, name: String, bytes: Long): OwnedDocument {
        check(metadata(temporary).bytes == bytes)
        val uri = checkNotNull(DocumentsContract.renameDocument(resolver, temporary.uri, name))
        return OwnedDocument(uri, ReportCopyName(name, temporary = false))
    }

    override fun verifyPublished(document: OwnedDocument, bytes: Long) {
        check(metadata(document).bytes == bytes)
    }

    override fun discard(document: OwnedDocument) {
        val metadata = metadata(document)
        check(metadata.flags and Document.FLAG_SUPPORTS_DELETE != 0)
        check(DocumentsContract.deleteDocument(resolver, document.uri))
    }

    private fun verifyChildUri(uri: Uri) {
        val id = DocumentsContract.getDocumentId(uri)
        check(id != treeId && uri == DocumentsContract.buildDocumentUriUsingTree(tree, id))
    }

    private fun metadata(document: OwnedDocument): Metadata {
        verifyChildUri(document.uri)
        val columns = arrayOf(Document.COLUMN_DISPLAY_NAME, Document.COLUMN_FLAGS, Document.COLUMN_SIZE)
        return checkNotNull(resolver.query(document.uri, columns, null, null, null)).use { cursor ->
            check(cursor.moveToFirst())
            val displayName = checkNotNull(cursor.getString(0))
            check(document.name.matches(displayName))
            Metadata(
                displayName = displayName,
                flags = cursor.getInt(1),
                bytes = if (cursor.isNull(2)) null else cursor.getLong(2),
            )
        }
    }

    internal data class OwnedDocument(val uri: Uri, val name: ReportCopyName)

    private data class Metadata(val displayName: String, val flags: Int, val bytes: Long?)
}
