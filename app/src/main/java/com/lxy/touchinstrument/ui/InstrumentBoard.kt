package com.lxy.touchinstrument.ui

import android.graphics.Paint
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.nativeCanvas
import com.lxy.touchinstrument.music.InstrumentPreset
import com.lxy.touchinstrument.music.MusicKey

@Composable
internal fun InstrumentBoard(
    padLayout: List<PadArea>,
    keyLayout: List<KeyArea>,
    instrumentLayout: List<InstrumentArea>,
    sustainArea: SustainArea?,
    selectedKey: MusicKey,
    selectedInstrument: InstrumentPreset,
    activePadIds: Set<Int>,
    isReady: Boolean,
    sustainOn: Boolean,
    modifier: Modifier = Modifier,
) {
    Canvas(modifier = modifier.fillMaxSize()) {
        drawBoard(
            padLayout = padLayout,
            keyLayout = keyLayout,
            instrumentLayout = instrumentLayout,
            sustainArea = sustainArea,
            selectedKey = selectedKey,
            selectedInstrument = selectedInstrument,
            activePadIds = activePadIds,
            isReady = isReady,
            sustainOn = sustainOn,
        )
    }
}

private fun DrawScope.drawBoard(
    padLayout: List<PadArea>,
    keyLayout: List<KeyArea>,
    instrumentLayout: List<InstrumentArea>,
    sustainArea: SustainArea?,
    selectedKey: MusicKey,
    selectedInstrument: InstrumentPreset,
    activePadIds: Set<Int>,
    isReady: Boolean,
    sustainOn: Boolean,
) {
    drawBackground()
    drawHeader(selectedKey, selectedInstrument, isReady)
    drawKeySelector(keyLayout, selectedKey, isReady)
    drawInstrumentSelector(instrumentLayout, selectedInstrument, isReady)
    if (sustainArea != null) drawSustainButton(sustainArea, sustainOn)
    drawRowLabels(padLayout)
    padLayout.forEach { area -> drawPad(area, area.pad.id in activePadIds) }
}

private fun DrawScope.drawSustainButton(area: SustainArea, sustainOn: Boolean) {
    val rect = area.rect
    val cornerRadius = CornerRadius(rect.height * 0.42f, rect.height * 0.42f)
    drawRoundRect(
        color = if (sustainOn) Color(0xFFE0B048) else Color.White.copy(alpha = 0.10f),
        topLeft = Offset(rect.left, rect.top),
        size = Size(rect.width, rect.height),
        cornerRadius = cornerRadius,
    )
    drawRoundRect(
        color = if (sustainOn) Color.White.copy(alpha = 0.55f) else Color.White.copy(alpha = 0.22f),
        topLeft = Offset(rect.left, rect.top),
        size = Size(rect.width, rect.height),
        cornerRadius = cornerRadius,
        style = Stroke(width = 1.5f),
    )

    val dotRadius = rect.height * 0.18f
    val dotCenter = Offset(rect.left + rect.height * 0.58f, rect.center.y)
    drawCircle(
        color = if (sustainOn) Color(0xFF3A2400) else Color.White.copy(alpha = 0.45f),
        radius = dotRadius,
        center = dotCenter,
    )

    val labelPaint = textPaint(
        color = if (sustainOn) 0xFF2A1A00.toInt() else 0xCCFFFFFF.toInt(),
        textSize = (rect.height * 0.42f).coerceIn(14f, 20f),
        bold = true,
        align = Paint.Align.CENTER,
    )
    val textCenterX = (dotCenter.x + rect.right) / 2f + dotRadius * 0.4f
    drawContext.canvas.nativeCanvas.drawText(
        if (sustainOn) "Hold ON" else "Hold",
        textCenterX,
        rect.center.y + labelPaint.textSize * 0.34f,
        labelPaint,
    )
}

private fun DrawScope.drawBackground() {
    drawRect(
        brush = Brush.verticalGradient(
            colors = listOf(
                Color(0xFF121926),
                Color(0xFF1C2530),
                Color(0xFF0B1118),
            ),
        ),
    )
    drawRect(
        brush = Brush.radialGradient(
            colors = listOf(Color(0x6640D6C8), Color.Transparent),
            center = Offset(size.width * 0.55f, size.height * 0.38f),
            radius = size.width * 0.55f,
        ),
    )
    repeat(7) { index ->
        val y = size.height * (0.29f + index * 0.085f)
        drawLine(
            color = Color.White.copy(alpha = 0.055f),
            start = Offset(size.width * 0.05f, y),
            end = Offset(size.width * 0.96f, y),
            strokeWidth = 1f,
        )
    }
}

private fun DrawScope.drawHeader(
    selectedKey: MusicKey,
    selectedInstrument: InstrumentPreset,
    isReady: Boolean,
) {
    val titlePaint = textPaint(
        color = android.graphics.Color.WHITE,
        textSize = (size.height * 0.045f).coerceIn(22f, 36f),
        bold = true,
        align = Paint.Align.LEFT,
    )
    val smallPaint = textPaint(
        color = 0xB8FFFFFF.toInt(),
        textSize = (size.height * 0.024f).coerceIn(13f, 20f),
        align = Paint.Align.LEFT,
    )
    drawContext.canvas.nativeCanvas.drawText(
        "Touch Instrument",
        size.width * 0.055f,
        size.height * 0.105f,
        titlePaint,
    )
    drawContext.canvas.nativeCanvas.drawText(
        if (isReady) "${selectedInstrument.label} - ${selectedKey.label} major" else "Loading voices",
        size.width * 0.058f,
        size.height * 0.15f,
        smallPaint,
    )
}

private fun DrawScope.drawKeySelector(
    keyLayout: List<KeyArea>,
    selectedKey: MusicKey,
    isReady: Boolean,
) {
    val keyPaint = textPaint(
        color = android.graphics.Color.WHITE,
        textSize = (size.height * 0.024f).coerceIn(14f, 20f),
        bold = true,
        align = Paint.Align.CENTER,
    )
    val labelPaint = textPaint(
        color = 0xB8FFFFFF.toInt(),
        textSize = (size.height * 0.018f).coerceIn(10f, 14f),
        align = Paint.Align.RIGHT,
    )

    val first = keyLayout.firstOrNull() ?: return
    drawContext.canvas.nativeCanvas.drawText(
        "Key",
        first.rect.left - size.width * 0.012f,
        first.rect.center.y + keyPaint.textSize * 0.34f,
        labelPaint,
    )

    keyLayout.forEach { area ->
        val selected = area.key == selectedKey
        val rect = area.rect
        drawRoundRect(
            color = when {
                selected -> Color(0xFF40D6C8)
                isReady -> Color.White.copy(alpha = 0.12f)
                else -> Color.White.copy(alpha = 0.06f)
            },
            topLeft = Offset(rect.left, rect.top),
            size = Size(rect.width, rect.height),
            cornerRadius = CornerRadius(rect.height * 0.42f, rect.height * 0.42f),
        )
        drawRoundRect(
            color = if (selected) Color.White.copy(alpha = 0.45f) else Color.White.copy(alpha = 0.18f),
            topLeft = Offset(rect.left, rect.top),
            size = Size(rect.width, rect.height),
            cornerRadius = CornerRadius(rect.height * 0.42f, rect.height * 0.42f),
            style = Stroke(width = 1.5f),
        )
        drawContext.canvas.nativeCanvas.drawText(
            area.key.label,
            rect.center.x,
            rect.center.y + keyPaint.textSize * 0.34f,
            keyPaint,
        )
    }
}

private fun DrawScope.drawInstrumentSelector(
    instrumentLayout: List<InstrumentArea>,
    selectedInstrument: InstrumentPreset,
    isReady: Boolean,
) {
    val voicePaint = textPaint(
        color = android.graphics.Color.WHITE,
        textSize = (size.height * 0.021f).coerceIn(12f, 17f),
        bold = true,
        align = Paint.Align.CENTER,
    )
    val labelPaint = textPaint(
        color = 0xB8FFFFFF.toInt(),
        textSize = (size.height * 0.018f).coerceIn(10f, 14f),
        align = Paint.Align.RIGHT,
    )

    val first = instrumentLayout.firstOrNull() ?: return
    drawContext.canvas.nativeCanvas.drawText(
        "Voice",
        first.rect.left - size.width * 0.012f,
        first.rect.center.y + voicePaint.textSize * 0.34f,
        labelPaint,
    )

    instrumentLayout.forEach { area ->
        val selected = area.instrument == selectedInstrument
        val rect = area.rect
        drawRoundRect(
            color = when {
                selected -> Color(0xFFE0B048)
                isReady -> Color.White.copy(alpha = 0.11f)
                else -> Color.White.copy(alpha = 0.055f)
            },
            topLeft = Offset(rect.left, rect.top),
            size = Size(rect.width, rect.height),
            cornerRadius = CornerRadius(rect.height * 0.38f, rect.height * 0.38f),
        )
        drawRoundRect(
            color = if (selected) Color.White.copy(alpha = 0.42f) else Color.White.copy(alpha = 0.17f),
            topLeft = Offset(rect.left, rect.top),
            size = Size(rect.width, rect.height),
            cornerRadius = CornerRadius(rect.height * 0.38f, rect.height * 0.38f),
            style = Stroke(width = 1.5f),
        )
        drawContext.canvas.nativeCanvas.drawText(
            area.instrument.label,
            rect.center.x,
            rect.center.y + voicePaint.textSize * 0.34f,
            voicePaint,
        )
    }
}

private fun DrawScope.drawRowLabels(padLayout: List<PadArea>) {
    val rows = padLayout.groupBy { it.pad.rowIndex }.toSortedMap()
    val labelPaint = textPaint(
        color = 0xDFFFFFFF.toInt(),
        textSize = (size.height * 0.034f).coerceIn(18f, 28f),
        bold = true,
        align = Paint.Align.CENTER,
    )
    val octavePaint = textPaint(
        color = 0x91FFFFFF.toInt(),
        textSize = (size.height * 0.022f).coerceIn(12f, 18f),
        align = Paint.Align.CENTER,
    )

    rows.forEach { (_, rowAreas) ->
        val first = rowAreas.first()
        val y = first.center.y
        val x = size.width * 0.067f
        drawCircle(
            color = Color.White.copy(alpha = 0.07f),
            radius = first.radius * 0.68f,
            center = Offset(x, y),
            style = Stroke(width = 2f),
        )
        drawContext.canvas.nativeCanvas.drawText(first.pad.rowLabel, x, y - first.radius * 0.06f, labelPaint)
        drawContext.canvas.nativeCanvas.drawText(first.pad.noteName, x, y + first.radius * 0.40f, octavePaint)
    }
}

private fun DrawScope.drawPad(area: PadArea, isActive: Boolean) {
    val radius = if (isActive) area.radius * 1.08f else area.radius
    val center = area.center

    if (isActive) {
        drawCircle(
            color = Color(0x6640D6C8),
            radius = radius * 1.35f,
            center = center,
        )
    }

    drawCircle(
        color = if (isActive) Color(0xFFE9FFFA) else Color(0xDDF5F6EE),
        radius = radius,
        center = center,
    )
    drawCircle(
        color = if (isActive) Color(0xFF40D6C8) else Color(0x663DD6C7),
        radius = radius,
        center = center,
        style = Stroke(width = radius * 0.08f),
    )
    drawCircle(
        color = Color.White.copy(alpha = 0.38f),
        radius = radius * 0.72f,
        center = center,
        style = Stroke(width = 1.5f),
    )

    drawPadText(area, isActive)
}

private fun DrawScope.drawPadText(area: PadArea, isActive: Boolean) {
    val center = area.center
    val color = if (isActive) 0xFF176B66.toInt() else 0xFF227C79.toInt()
    val degreePaint = textPaint(
        color = color,
        textSize = area.radius * 0.78f,
        bold = true,
        align = Paint.Align.CENTER,
    )
    val solfegePaint = textPaint(
        color = color,
        textSize = area.radius * 0.21f,
        bold = true,
        align = Paint.Align.CENTER,
    )
    val notePaint = textPaint(
        color = 0xB0162524.toInt(),
        textSize = area.radius * 0.19f,
        align = Paint.Align.CENTER,
    )

    drawContext.canvas.nativeCanvas.drawText(
        area.pad.degree.toString(),
        center.x,
        center.y - area.radius * 0.03f,
        degreePaint,
    )
    drawContext.canvas.nativeCanvas.drawText(
        area.pad.solfege,
        center.x,
        center.y + area.radius * 0.34f,
        solfegePaint,
    )
    drawContext.canvas.nativeCanvas.drawText(
        area.pad.noteName,
        center.x,
        center.y + area.radius * 0.58f,
        notePaint,
    )
}
