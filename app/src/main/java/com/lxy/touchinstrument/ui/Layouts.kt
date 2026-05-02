package com.lxy.touchinstrument.ui

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import com.lxy.touchinstrument.music.InstrumentPreset
import com.lxy.touchinstrument.music.MusicKey
import com.lxy.touchinstrument.music.NotePad

internal data class PadArea(
    val pad: NotePad,
    val center: Offset,
    val radius: Float,
)

internal data class KeyArea(
    val key: MusicKey,
    val rect: Rect,
)

internal data class InstrumentArea(
    val instrument: InstrumentPreset,
    val rect: Rect,
)

internal data class SustainArea(val rect: Rect)

private const val PadHitRadiusMultiplier = 1.35f
private const val PadHitMinExtraPx = 24f

internal fun buildPadLayout(size: Size, pads: List<NotePad>): List<PadArea> {
    // Cap radius first by both screen dimensions, then derive horizontal padding from radius so
    // circles never clip the screen edge. Width term assumes ~2.7 column-step widths per radius.
    val radius = minOf(
        size.height * 0.105f,
        size.width / 18f,
    ).coerceIn(48f, 110f)

    // Left gutter must clear the row label ring (centered at 0.067*width with radius ~0.68*r)
    // plus a margin before the leftmost pad circle starts.
    val leftGutter = (size.width * 0.067f + radius * 1.68f + 18f).coerceAtLeast(radius + 18f)
    val rightPadding = radius + 18f
    val gridWidth = size.width - leftGutter - rightPadding
    val columnStep = gridWidth / 6f
    val rowYs = listOf(size.height * 0.40f, size.height * 0.63f, size.height * 0.84f)

    return pads.map { pad ->
        PadArea(
            pad = pad,
            center = Offset(
                x = leftGutter + columnStep * pad.columnIndex,
                y = rowYs[pad.rowIndex],
            ),
            radius = radius,
        )
    }
}

internal fun buildKeySelectorLayout(size: Size, keys: List<MusicKey>): List<KeyArea> {
    val totalWidth = (size.width * 0.52f).coerceIn(420f, 820f)
    val height = (size.height * 0.047f).coerceIn(34f, 46f)
    val gap = (size.width * 0.006f).coerceIn(6f, 12f)
    val buttonWidth = (totalWidth - gap * (keys.size - 1)) / keys.size
    val left = size.width - size.width * 0.055f - totalWidth
    val top = size.height * 0.064f

    return keys.mapIndexed { index, key ->
        val x = left + index * (buttonWidth + gap)
        KeyArea(
            key = key,
            rect = Rect(
                left = x,
                top = top,
                right = x + buttonWidth,
                bottom = top + height,
            ),
        )
    }
}

internal fun buildInstrumentSelectorLayout(
    size: Size,
    instruments: List<InstrumentPreset>,
): List<InstrumentArea> {
    val columns = 4
    val rows = (instruments.size + columns - 1) / columns
    val totalWidth = (size.width * 0.52f).coerceIn(420f, 820f)
    val height = (size.height * 0.045f).coerceIn(32f, 44f)
    val gapX = (size.width * 0.008f).coerceIn(8f, 14f)
    val gapY = (size.height * 0.010f).coerceIn(6f, 10f)
    val buttonWidth = (totalWidth - gapX * (columns - 1)) / columns
    val left = size.width - size.width * 0.055f - totalWidth
    val top = size.height * 0.135f

    return instruments.mapIndexed { index, instrument ->
        val row = index / columns
        val column = index % columns
        val x = left + column * (buttonWidth + gapX)
        val y = top + row * (height + gapY)
        InstrumentArea(
            instrument = instrument,
            rect = Rect(
                left = x,
                top = y,
                right = x + buttonWidth,
                bottom = y + height,
            ),
        )
    }.take(columns * rows)
}

internal fun buildSustainLayout(size: Size): SustainArea {
    val width = (size.width * 0.115f).coerceIn(120f, 190f)
    val height = (size.height * 0.058f).coerceIn(40f, 56f)
    val left = size.width * 0.055f
    val top = size.height * 0.195f
    return SustainArea(
        rect = Rect(left = left, top = top, right = left + width, bottom = top + height),
    )
}

internal fun List<PadArea>.hitTest(point: Offset): PadArea? {
    var closest: PadArea? = null
    var closestDistanceSquared = Float.POSITIVE_INFINITY

    for (area in this) {
        val dx = point.x - area.center.x
        val dy = point.y - area.center.y
        val distanceSquared = dx * dx + dy * dy
        val hitRadius = maxOf(
            area.radius * PadHitRadiusMultiplier,
            area.radius + PadHitMinExtraPx,
        )

        if (distanceSquared <= hitRadius * hitRadius &&
            distanceSquared < closestDistanceSquared
        ) {
            closest = area
            closestDistanceSquared = distanceSquared
        }
    }

    return closest
}

internal fun List<KeyArea>.hitTest(point: Offset): KeyArea? =
    firstOrNull { area -> area.rect.contains(point) }

internal fun List<InstrumentArea>.hitTestInstrument(point: Offset): InstrumentArea? =
    firstOrNull { area -> area.rect.contains(point) }

internal fun SustainArea.contains(point: Offset): Boolean = rect.contains(point)
