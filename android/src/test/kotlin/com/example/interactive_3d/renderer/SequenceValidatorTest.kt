package com.example.interactive_3d.renderer

import kotlin.test.Test
import kotlin.test.assertFalse
import kotlin.test.assertTrue

internal class SequenceValidatorTest {

    private fun validator(vararg configs: Map<String, Any>) =
        SequenceValidator().apply { configure(configs.toList()) }

    private fun group(
        name: String,
        order: List<String>,
        bidirectional: Boolean = false,
        tied: String? = null,
    ): Map<String, Any> = buildMap {
        put("group", name)
        put("order", order)
        put("bidirectional", bidirectional)
        if (tied != null) put("tiedGroup", tied)
    }

    @Test
    fun allowsEveryTapWithoutAConfig() {
        assertTrue(SequenceValidator().isTapAllowed("A", emptySet()))
    }

    @Test
    fun allowsAnyFirstPickInAGroup() {
        val v = validator(group("T", listOf("A", "B", "C")))

        assertTrue(v.isTapAllowed("C", emptySet()))
    }

    @Test
    fun allowsOnlyTheNextNeighbourOnceStarted() {
        val v = validator(group("T", listOf("A", "B", "C")))

        assertTrue(v.isTapAllowed("B", setOf("A")))
        assertFalse(v.isTapAllowed("C", setOf("A")))
    }

    @Test
    fun rejectsStepsBackwardUnlessBidirectional() {
        val oneWay = validator(group("T", listOf("A", "B", "C")))
        val twoWay = validator(group("T", listOf("A", "B", "C"), bidirectional = true))

        assertFalse(oneWay.isTapAllowed("A", setOf("B")))
        assertTrue(twoWay.isTapAllowed("A", setOf("B")))
    }

    @Test
    fun alwaysAllowsDeselecting() {
        val v = validator(group("T", listOf("A", "B", "C")))

        assertTrue(v.isTapAllowed("C", setOf("A", "C")))
    }

    @Test
    fun neverRestrictsPartsOutsideEveryGroup() {
        val v = validator(group("T", listOf("A", "B")))

        assertTrue(v.isTapAllowed("Gum", setOf("A")))
    }

    @Test
    fun startsATiedGroupOnlyAtTheMatchingPosition() {
        val v = validator(
            group("Lower", listOf("L1", "L2", "L3")),
            group("Upper", listOf("U1", "U2", "U3"), tied = "Lower"),
        )

        assertTrue(v.isTapAllowed("U2", setOf("L2")))
        assertFalse(v.isTapAllowed("U3", setOf("L2")))
    }

    @Test
    fun skipsConfigsWithMissingFields() {
        val v = validator(mapOf("group" to "T", "order" to listOf("A", "B", "C")))

        assertTrue(v.isTapAllowed("C", setOf("A")))
    }

    @Test
    fun resetRemovesEveryRule() {
        val v = validator(group("T", listOf("A", "B", "C")))

        v.reset()

        assertTrue(v.isTapAllowed("C", setOf("A")))
    }
}
