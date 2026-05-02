package com.lxy.touchinstrument.ui

import android.graphics.Paint
import android.graphics.Typeface

internal fun textPaint(
    color: Int,
    textSize: Float,
    bold: Boolean = false,
    align: Paint.Align = Paint.Align.CENTER,
): Paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
    this.color = color
    this.textSize = textSize
    this.textAlign = align
    typeface = Typeface.create(
        Typeface.SANS_SERIF,
        if (bold) Typeface.BOLD else Typeface.NORMAL,
    )
}
