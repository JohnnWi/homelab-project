package com.homelab.app.data.repository

import junit.framework.TestCase.assertEquals
import junit.framework.TestCase.assertNull
import junit.framework.TestCase.assertTrue
import kotlinx.serialization.json.Json
import org.junit.Test

class MealieRepositoryTest {
    private fun json(raw: String) = Json.parseToJsonElement(raw)

    @Test
    fun `self requires an identity and version is optional`() {
        assertEquals("fixture", parseMealieUser(json("""{"username":"fixture"}""")))
        assertEquals("alias", parseMealieUser(json("""{"username":null,"fullName":"alias"}""")))
        assertEquals("a@example.invalid", parseMealieUser(json("""{"email":"a@example.invalid"}""")))
        assertTrue(runCatching { parseMealieUser(json("{}")) }.isFailure)
        assertNull(parseMealieVersion(json("{}")))
        assertEquals("1.2.3", parseMealieVersion(json("""{"version":"1.2.3","production":true}""")))
    }

    @Test
    fun `statistics require all five household counts`() {
        val data = json("""{"totalRecipes":9,"totalUsers":2,"totalCategories":3,"totalTags":4,"totalTools":0}""")
        assertEquals(MealieStatistics(9, 2, 3, 4, 0), parseMealieStatistics(data))
        assertTrue(runCatching { parseMealieStatistics(json("{}")) }.isFailure)
    }

    @Test
    fun `unordered recipes use creation time for ties and invalid dates`() {
        val recipes =
            parseMealieRecipes(
                json(
                    """{"page":1,"perPage":10,"total":4,"totalPages":1,"items":[
            {"name":"D","dateAdded":"invalid","rating":null},
            {"name":"C","dateAdded":"2025-01-02","createdAt":"2025-01-02T10:00:00+02:00"},
            {"name":"A","dateAdded":"bad","createdAt":"2025-01-03T08:30:00Z","rating":4.5,
             "recipeCategory":[{"name":"First"},{"name":"Second"}],"tags":[{"name":"Ignored"}]},
            {"name":"B","dateAdded":"2025-01-02","createdAt":"2025-01-02T09:00:00.123"}
        ]}""",
                ),
            )
        assertEquals(listOf("A", "B", "C", "D"), recipes.map { it.name })
        assertEquals("First", recipes.first().category)
        assertEquals(4.5, requireNotNull(recipes.first().rating), 0.0)
        assertNull(recipes.last().dateAdded)
        assertNull(recipes.last().rating)
    }

    @Test
    fun `meal labels prefer title then recipe then text`() {
        assertTrue(parseMealieMeals(json("[]")).isEmpty())
        val meals =
            parseMealieMeals(
                json(
                    """[
            {"title":"A","recipe":{"name":"Other"},"text":"Other"},
            {"title":" ","recipe":{"name":"B"},"text":"Other"},
            {"title":null,"recipe":null,"text":"C"}
        ]""",
                ),
            )
        assertEquals(listOf("A", "B", "C"), meals)
    }
}
