package com.homelab.app.data.repository

import android.content.Context
import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.preferencesOf
import androidx.datastore.preferences.core.stringPreferencesKey
import io.mockk.every
import io.mockk.mockk
import io.mockk.mockkStatic
import io.mockk.unmockkStatic
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Test

class BookmarksRepositoryTest {
    private val categories = stringPreferencesKey("categories_json")
    private val bookmarks = stringPreferencesKey("bookmarks_json")

    private fun repository(preferences: Preferences): BookmarksRepository {
        val context = mockk<Context>()
        val store = mockk<DataStore<Preferences>>()
        every { store.data } returns flowOf(preferences)
        mockkStatic(Context::bookmarksDataStore)
        try {
            every { context.bookmarksDataStore } returns store
            return BookmarksRepository(context, Json)
        } finally {
            unmockkStatic(Context::bookmarksDataStore)
        }
    }

    @Test
    fun `missing keys and empty arrays produce empty collections`() =
        runTest {
            val repo = repository(preferencesOf(bookmarks to "[]"))
            assertEquals(0, repo.bookmarks.first().size)
            assertEquals(0, repo.categories.first().size)
        }

    @Test
    fun `invalid categories preserve bookmark tags and defaults`() =
        runTest {
            val json = """[{"id":"1","categoryId":"ops","title":"NAS","url":"https://nas.local","tags":["storage"]}]"""
            val repo = repository(preferencesOf(categories to "{", bookmarks to json))
            val bookmark = repo.bookmarks.first().single()
            assertEquals("ops", bookmark.categoryId)
            assertEquals(listOf("storage"), bookmark.tags)
            assertEquals("", bookmark.description)
            assertEquals(0, repo.categories.first().size)
        }

    @Test
    fun `missing required bookmark fields preserve valid categories`() =
        runTest {
            val json = """[{"id":"ops","name":"Operations","sortOrder":2}]"""
            val repo = repository(preferencesOf(categories to json, bookmarks to """[{"title":"NAS"}]"""))
            assertEquals(0, repo.bookmarks.first().size)
            val category = repo.categories.first().single()
            assertEquals("Operations", category.name)
            assertEquals(2, category.sortOrder)
        }
}
