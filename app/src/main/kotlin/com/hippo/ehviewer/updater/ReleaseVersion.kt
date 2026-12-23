package com.hippo.ehviewer.updater

/** Compare complete release numbers, including the custom fourth component.
 * GitHub's latest-release endpoint supplies stable tags. Local snapshot builds
 * compare against the corresponding release number; unknown tags are ignored.
 */
internal fun isNewerRelease(candidate: String, installed: String): Boolean {
    fun parse(value: String): List<Long>? {
        val normalized = value.trim().removePrefix("v").removePrefix("V")
            .removeSuffix("-SNAPSHOT")
        if (!normalized.matches(Regex("[0-9]+(?:\\.[0-9]+)*"))) return null
        return normalized.split('.').map { it.toLongOrNull() ?: return null }
    }
    val next = parse(candidate) ?: return false
    val current = parse(installed) ?: return false
    for (index in 0 until maxOf(next.size, current.size)) {
        val comparison = (next.getOrElse(index) { 0L }).compareTo(current.getOrElse(index) { 0L })
        if (comparison != 0) return comparison > 0
    }
    return false
}

/** Public custom release assets omit the upstream channel token. */
internal fun matchesCustomReleaseAsset(name: String, abi: String, version: String? = null): Boolean {
    val match = Regex("LocalViewer-([0-9]+(?:\\.[0-9]+){3})-${Regex.escape(abi)}\\.apk", RegexOption.IGNORE_CASE)
        .matchEntire(name) ?: return false
    val tag = version?.trim()?.removePrefix("v")?.removePrefix("V")
    return tag == null || match.groupValues[1] == tag
}
