package com.example.interactive_3d.renderer

import kotlin.math.abs
import kotlin.math.tan
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

internal class CameraControllerTest {

    private fun camera(halfExtent: FloatArray = floatArrayOf(1f, 1f, 1f)) =
        CameraController().apply { fitToBoundingBox(floatArrayOf(0f, 0f, 0f), halfExtent) }

    private fun assertClose(expected: Float, actual: Float, tolerance: Float = 1e-4f) =
        assertTrue(abs(expected - actual) <= tolerance, "expected $expected but was $actual")

    @Test
    fun zoomByStaysWithinHalfToThree() {
        val c = camera()

        c.zoomBy(100f)
        assertEquals(3f, c.zoomLevel)

        c.zoomBy(-100f)
        assertEquals(0.5f, c.zoomLevel)
    }

    @Test
    fun zoomByNeverMovesAgainstItsStepPastTheRange() {
        val c = camera()
        c.setZoom(5f)

        c.zoomBy(0.5f)
        assertEquals(5f, c.zoomLevel)

        c.zoomBy(-0.5f)
        assertEquals(4.5f, c.zoomLevel)
    }

    @Test
    fun setZoomIgnoresLevelsAtOrBelowZero() {
        val c = camera()
        c.setZoom(2f)

        c.setZoom(0f)
        c.setZoom(-1f)

        assertEquals(2f, c.zoomLevel)
    }

    @Test
    fun pinchFollowsTheFingersAndReachesTen() {
        val c = camera()

        c.onScale(4f)
        assertClose(2f, c.zoomLevel)

        c.onScale(1000f)
        assertEquals(10f, c.zoomLevel)
    }

    @Test
    fun pinchIgnoresInvalidSteps() {
        val c = camera()

        assertFalse(c.onScale(0f))
        assertFalse(c.onScale(Float.NaN))
        assertEquals(1f, c.zoomLevel)
    }

    @Test
    fun orbitTurnsAHundredthOfARadianPerPixelAndStopsAtThePoles() {
        val c = camera()

        c.onPan(10f, 0f)
        assertClose(-0.1f, c.orbitAngleY)

        c.onPan(0f, 1000f)
        assertEquals(1.4f, c.orbitAngleX)
    }

    @Test
    fun twoFingerDragMovesTheTargetAgainstTheFingers() {
        val c = camera()
        val height = 1000
        val worldPerPixel =
            (2.0 * c.orbitRadius * tan(Math.toRadians(45.0) / 2.0) / height).toFloat()

        assertTrue(c.onTranslate(10f, 0f, height))

        assertClose(-10f * worldPerPixel, c.targetPosition[0])
        assertClose(0f, c.targetPosition[1])
        assertClose(0f, c.targetPosition[2])
    }

    @Test
    fun twoFingerDragKeepsTheTargetInsideTheModel() {
        val c = camera()

        c.onTranslate(-1_000_000f, 1_000_000f, 1000)

        assertClose(1f, c.targetPosition[0])
        assertClose(1f, c.targetPosition[1])
    }

    @Test
    fun twoFingerDragStillMovesAFlatModelAfterOrbiting() {
        val c = camera(floatArrayOf(1f, 1f, 0f))
        c.onPan(80f, 0f)

        c.onTranslate(50f, 0f, 1000)

        assertTrue(abs(c.targetPosition[0]) > 1e-3f)
    }

    @Test
    fun twoFingerDragIgnoresAnEmptyViewport() {
        assertFalse(camera().onTranslate(10f, 0f, 0))
    }

    @Test
    fun fittingANewModelRecentersAndResetsTheOrbit() {
        val c = camera()
        c.onPan(30f, 30f)
        c.onTranslate(100f, 100f, 1000)

        c.fitToBoundingBox(floatArrayOf(2f, 3f, 4f), floatArrayOf(1f, 1f, 1f))

        assertEquals(listOf(2f, 3f, 4f), c.targetPosition.toList())
        assertEquals(0f, c.orbitAngleX)
        assertEquals(0f, c.orbitAngleY)
    }
}
