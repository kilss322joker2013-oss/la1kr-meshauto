package ru.mesh.nothing.feature.prompter

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import ru.mesh.nothing.theme.*

enum class StealthOverlayMode { PROMPTER, CALCULATOR, AOD_CLOCK }

@Composable
fun PrompterAndAntiSpyScreen() {
    var mode by remember { mutableStateOf(StealthOverlayMode.PROMPTER) }
    var cardIdx by remember { mutableStateOf(0) }

    val cards = remember {
        listOf(
            "1. ОПРЕДЕЛЕНИЕ\nЭлектромагнитная индукция — появление тока в замкнутом контуре при изменении магнитного потока Ф.",
            "2. ЗАКОН ФАРАДЕЯ\nE = -ΔФ / Δt\nМагнитный поток Ф = B · S · cos(α), измеряется в Веберах (Вб).",
            "3. ПРАВИЛО ЛЕНЦА\nИндукционный ток всегда препятствует изменению магнитного потока, которое его вызвало."
        )
    }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .pointerInput(mode) {
                detectTapGestures(
                    onDoubleTap = {
                        PlatformBridge.playClick()
                        mode = when (mode) {
                            StealthOverlayMode.PROMPTER -> StealthOverlayMode.CALCULATOR
                            StealthOverlayMode.CALCULATOR -> StealthOverlayMode.AOD_CLOCK
                            StealthOverlayMode.AOD_CLOCK -> StealthOverlayMode.PROMPTER
                        }
                    }
                )
            }
    ) {
        when (mode) {
            StealthOverlayMode.PROMPTER -> {
                Column(
                    modifier = Modifier.fillMaxSize().padding(16.dp),
                    verticalArrangement = Arrangement.SpaceBetween
                ) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween
                    ) {
                        Text("РЕЖИМ «СУФЛЁР» У ДОСКИ", style = NothingTypography.labelSmall, color = NothingPalette.NothingRed)
                        Text("2×ТАП = АНТИ-ПАЛЕВО", style = NothingTypography.labelSmall)
                    }

                    NothingCard(
                        modifier = Modifier.fillMaxWidth().weight(1f).padding(vertical = 14.dp),
                        accentBorder = true
                    ) {
                        Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                            Text(
                                text = cards[cardIdx],
                                fontFamily = FontFamily.Monospace,
                                fontWeight = FontWeight.Bold,
                                fontSize = 23.sp,
                                lineHeight = 31.sp,
                                color = NothingPalette.TextPrimary
                            )
                        }
                    }

                    DotProgressBar(progress = (cardIdx + 1).toFloat() / cards.size, totalDots = cards.size)
                    Spacer(Modifier.height(10.dp))

                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween
                    ) {
                        NothingPillButton("← НАЗАД", isPrimary = false, onClick = { if (cardIdx > 0) cardIdx-- })
                        NothingPillButton("КАЛЬКУЛЯТОР 🕶", isPrimary = false, onClick = { mode = StealthOverlayMode.CALCULATOR })
                        NothingPillButton("ДАЛЕЕ →", isPrimary = true, onClick = { cardIdx = (cardIdx + 1) % cards.size })
                    }
                }
            }

            StealthOverlayMode.CALCULATOR -> {
                NothingDotCalculator(onSecretUnlock = { mode = StealthOverlayMode.PROMPTER })
            }

            StealthOverlayMode.AOD_CLOCK -> {
                Box(
                    modifier = Modifier.fillMaxSize().background(NothingPalette.Black),
                    contentAlignment = Alignment.Center
                ) {
                    Column(horizontalAlignment = Alignment.CenterHorizontally) {
                        Text(
                            text = "10:15",
                            fontFamily = FontFamily.Monospace,
                            fontWeight = FontWeight.Bold,
                            fontSize = 64.sp,
                            letterSpacing = 4.sp,
                            color = NothingPalette.TextPrimary.copy(alpha = 0.72f)
                        )
                        Spacer(Modifier.height(6.dp))
                        Text("СР, 16 ДЕКАБРЯ • 86%", style = NothingTypography.labelSmall)
                    }
                }
            }
        }
    }
}

@Composable
private fun NothingDotCalculator(onSecretUnlock: () -> Unit) {
    var display by remember { mutableStateOf("0") }
    var firstVal by remember { mutableStateOf<Double?>(null) }
    var operator by remember { mutableStateOf<String?>(null) }
    var resetNext by remember { mutableStateOf(false) }

    fun inputDigit(d: String) {
        PlatformBridge.playClick()
        if (resetNext || display == "0") {
            display = d
            resetNext = false
        } else {
            display += d
        }
    }

    fun selectOp(op: String) {
        PlatformBridge.playClick()
        firstVal = display.toDoubleOrNull()
        operator = op
        resetNext = true
    }

    fun compute() {
        PlatformBridge.playClick()
        val a = firstVal ?: return
        val b = display.toDoubleOrNull() ?: return
        val result = when (operator) {
            "+" -> a + b
            "-" -> a - b
            "×" -> a * b
            "÷" -> if (b != 0.0) a / b else 0.0
            else -> b
        }
        display = if (result % 1.0 == 0.0) result.toLong().toString() else result.toString()
        firstVal = null
        operator = null
        resetNext = true
    }

    val keypad = listOf(
        listOf("AC", "+/-", "%", "÷"),
        listOf("7", "8", "9", "×"),
        listOf("4", "5", "6", "-"),
        listOf("1", "2", "3", "+"),
        listOf("0", ".", "BACK", "=")
    )

    Column(
        modifier = Modifier.fillMaxSize().background(NothingPalette.Black).padding(16.dp),
        verticalArrangement = Arrangement.Bottom
    ) {
        Text(
            text = display,
            fontFamily = FontFamily.Monospace,
            fontWeight = FontWeight.Bold,
            fontSize = 46.sp,
            color = NothingPalette.TextPrimary,
            textAlign = TextAlign.End,
            modifier = Modifier.fillMaxWidth().padding(bottom = 18.dp)
        )

        keypad.forEach { row ->
            Row(
                modifier = Modifier.fillMaxWidth().padding(vertical = 4.dp),
                horizontalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                row.forEach { key ->
                    val isOp = key in listOf("÷", "×", "-", "+", "=")
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .aspectRatio(1.15f)
                            .clip(CircleShape)
                            .background(if (isOp) NothingPalette.NothingRed else NothingPalette.SurfaceDark)
                            .border(1.dp, NothingPalette.BorderHairline, CircleShape)
                            .pointerInput(key) {
                                detectTapGestures(
                                    onLongPress = { if (key == "AC") onSecretUnlock() },
                                    onTap = {
                                        when (key) {
                                            "AC" -> { display = "0"; firstVal = null; operator = null }
                                            "+/-" -> display = if (display.startsWith("-")) display.drop(1) else "-$display"
                                            "%" -> display = ((display.toDoubleOrNull() ?: 0.0) / 100.0).toString()
                                            "." -> if (!display.contains(".")) display += "."
                                            "BACK" -> onSecretUnlock()
                                            "÷", "×", "-", "+" -> selectOp(key)
                                            "=" -> compute()
                                            else -> inputDigit(key)
                                        }
                                    }
                                )
                            },
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = key,
                            fontFamily = FontFamily.Monospace,
                            fontWeight = FontWeight.Bold,
                            fontSize = 18.sp,
                            color = NothingPalette.TextPrimary
                        )
                    }
                }
            }
        }
    }
}
