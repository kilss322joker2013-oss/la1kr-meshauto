package ru.mesh.nothing.theme

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

object NothingPalette {
    val Black = Color(0xFF000000)
    val SurfaceDark = Color(0xFF111113)
    val SurfaceElevated = Color(0xFF19191D)
    val BorderHairline = Color(0xFF28282E)
    val TextPrimary = Color(0xFFF5F5F7)
    val TextSecondary = Color(0xFF8E8E93)
    val NothingRed = Color(0xFFD71921)
    val MatrixGreen = Color(0xFF32D74B)
    val AmberWarn = Color(0xFFFF9F0A)
}

val NothingTypography = Typography(
    headlineMedium = TextStyle(
        fontFamily = FontFamily.Monospace,
        fontWeight = FontWeight.Bold,
        fontSize = 22.sp,
        letterSpacing = 1.2.sp,
        color = NothingPalette.TextPrimary
    ),
    titleMedium = TextStyle(
        fontFamily = FontFamily.Monospace,
        fontWeight = FontWeight.SemiBold,
        fontSize = 15.sp,
        letterSpacing = 0.6.sp,
        color = NothingPalette.TextPrimary
    ),
    bodyMedium = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.Normal,
        fontSize = 14.sp,
        lineHeight = 20.sp,
        color = NothingPalette.TextPrimary
    ),
    labelSmall = TextStyle(
        fontFamily = FontFamily.Monospace,
        fontWeight = FontWeight.Medium,
        fontSize = 11.sp,
        letterSpacing = 1.sp,
        color = NothingPalette.TextSecondary
    )
)

@Composable
fun NothingExpressiveTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = darkColorScheme(
            primary = NothingPalette.NothingRed,
            background = NothingPalette.Black,
            surface = NothingPalette.SurfaceDark,
            onPrimary = NothingPalette.TextPrimary,
            onBackground = NothingPalette.TextPrimary,
            onSurface = NothingPalette.TextPrimary
        ),
        typography = NothingTypography,
        content = content
    )
}

@Composable
fun DotMatrixBackground(
    modifier: Modifier = Modifier,
    dotSpacing: Dp = 18.dp,
    dotColor: Color = Color(0xFF1D1D22),
    content: @Composable BoxScope.() -> Unit
) {
    Box(modifier = modifier.background(NothingPalette.Black)) {
        Canvas(modifier = Modifier.fillMaxSize()) {
            val step = dotSpacing.toPx()
            val radius = 1.15.dp.toPx()
            var x = step / 2f
            while (x < size.width) {
                var y = step / 2f
                while (y < size.height) {
                    drawCircle(color = dotColor, radius = radius, center = Offset(x, y))
                    y += step
                }
                x += step
            }
        }
        content()
    }
}

@Composable
fun NothingCard(
    modifier: Modifier = Modifier,
    accentBorder: Boolean = false,
    content: @Composable ColumnScope.() -> Unit
) {
    Surface(
        modifier = modifier.fillMaxWidth(),
        shape = RoundedCornerShape(22.dp),
        color = NothingPalette.SurfaceDark,
        border = BorderStroke(
            width = 1.dp,
            color = if (accentBorder) NothingPalette.NothingRed else NothingPalette.BorderHairline
        )
    ) {
        Column(modifier = Modifier.padding(16.dp), content = content)
    }
}

@Composable
fun DotProgressBar(
    progress: Float,
    modifier: Modifier = Modifier,
    totalDots: Int = 24,
    activeColor: Color = NothingPalette.NothingRed
) {
    val activeCount = (progress.coerceIn(0f, 1f) * totalDots).toInt()
    Row(
        modifier = modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically
    ) {
        repeat(totalDots) { index ->
            Box(
                modifier = Modifier
                    .size(5.5.dp)
                    .clip(CircleShape)
                    .background(if (index < activeCount) activeColor else NothingPalette.BorderHairline)
            )
        }
    }
}

@Composable
fun NothingPillButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    isPrimary: Boolean = true
) {
    val bg = if (isPrimary) NothingPalette.NothingRed else NothingPalette.SurfaceElevated
    val border = if (isPrimary) NothingPalette.NothingRed else NothingPalette.BorderHairline
    Box(
        modifier = modifier
            .clip(CircleShape)
            .background(bg)
            .border(1.dp, border, CircleShape)
            .clickable {
                PlatformBridge.playClick()
                onClick()
            }
            .padding(horizontal = 16.dp, vertical = 9.dp),
        contentAlignment = Alignment.Center
    ) {
        Text(
            text = text.uppercase(),
            style = NothingTypography.labelSmall.copy(
                color = NothingPalette.TextPrimary,
                fontWeight = FontWeight.Bold
            )
        )
    }
}

object PlatformBridge {
    var onPlayClickSound: () -> Unit = {}
    var onPulseGlyphTorch: (pulses: Int) -> Unit = {}
    var onUpdateLiveActivity: (subject: String, room: String, remainingSeconds: Int, progress: Float) -> Unit = { _, _, _, _ -> }
    var onOpenWallCameraOcr: (onResult: (String) -> Unit) -> Unit = { cb ->
        cb("OCR Стены: E = -ΔФ/Δt при ΔФ = 0.6 Вб, Δt = 0.3 с → Ответ: -2 В")
    }
    var onWhisperTranscribe: (recording: Boolean, onResult: (String) -> Unit) -> Unit = { recording, cb ->
        if (!recording) cb("В чём отличие магнитного потока от магнитной индукции?")
    }
    var onExportDayCardImage: (summaryText: String) -> Unit = {}

    fun playClick() = onPlayClickSound()
    fun pulseGlyph(pulses: Int = 2) = onPulseGlyphTorch(pulses)
}
