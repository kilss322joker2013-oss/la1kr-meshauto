package ru.mesh.nothing.feature.analytics

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import ru.mesh.nothing.data.MeshExtraSummary
import ru.mesh.nothing.theme.*
import kotlin.math.abs
import kotlin.math.roundToInt

data class WeightedMark(val value: Int, val weight: Int)

data class SubjectProgress(
    val name: String,
    val initialMarks: List<WeightedMark>,
    val daysWithoutMarks: Int
)

data class ControlRadarEvent(
    val subject: String,
    val kind: String,
    val topic: String,
    val daysLeft: Int
)

fun calcWeightedAvg(marks: List<WeightedMark>): Double {
    if (marks.isEmpty()) return 0.0
    return marks.sumOf { it.value * it.weight }.toDouble() / marks.sumOf { it.weight }
}

fun calcBoardCallProbability(avg: Double, daysWithoutMarks: Int): Int {
    val borderlineScore = when {
        abs(avg - 4.5) <= 0.08 -> 44
        abs(avg - 3.5) <= 0.08 -> 46
        abs(avg - 2.5) <= 0.08 -> 50
        else -> 12
    }
    val absenceScore = (daysWithoutMarks * 4).coerceAtMost(46)
    return (borderlineScore + absenceScore).coerceIn(5, 99)
}

@Composable
fun AnalyticsAndExtrasScreen(meshExtras: MeshExtraSummary) {
    val subjects = remember {
        listOf(
            SubjectProgress("Алгебра", listOf(WeightedMark(4, 1), WeightedMark(5, 2), WeightedMark(4, 1)), daysWithoutMarks = 11),
            SubjectProgress("Физика", listOf(WeightedMark(3, 2), WeightedMark(4, 1), WeightedMark(3, 1)), daysWithoutMarks = 9),
            SubjectProgress("История", listOf(WeightedMark(5, 1), WeightedMark(4, 1)), daysWithoutMarks = 14)
        )
    }

    val upcomingTests = remember {
        listOf(
            ControlRadarEvent("Физика", "КОНТРОЛЬНАЯ", "Электромагнитная индукция", daysLeft = 2),
            ControlRadarEvent("Химия", "ЛАБОРАТОРНАЯ", "Качественные реакции", daysLeft = 4),
            ControlRadarEvent("Русский язык", "ДИКТАНТ", "Правописание Н и НН", daysLeft = 5)
        )
    }

    LazyColumn(
        modifier = Modifier
            .fillMaxSize()
            .padding(horizontal = 16.dp, vertical = 10.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        // 1. Радар «Кандидат к доске»
        item {
            NothingCard(accentBorder = true) {
                Text("РАДАР «КАНДИДАТ К ДОСКЕ»", style = NothingTypography.labelSmall, color = NothingPalette.NothingRed)
                Spacer(Modifier.height(8.dp))
                subjects.forEach { subj ->
                    val avg = calcWeightedAvg(subj.initialMarks)
                    val risk = calcBoardCallProbability(avg, subj.daysWithoutMarks)
                    Row(
                        modifier = Modifier.fillMaxWidth().padding(vertical = 4.dp),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Column {
                            Text(subj.name, style = NothingTypography.titleMedium)
                            Text("Балл: ${formatScore(avg)} • Без оценок: ${subj.daysWithoutMarks} дн.", style = NothingTypography.labelSmall)
                        }
                        Box(
                            modifier = Modifier
                                .clip(CircleShape)
                                .background(if (risk >= 75) NothingPalette.NothingRed else NothingPalette.SurfaceElevated)
                                .padding(horizontal = 10.dp, vertical = 5.dp)
                        ) {
                            Text(
                                "РИСК $risk%",
                                style = NothingTypography.labelSmall.copy(color = NothingPalette.TextPrimary, fontWeight = FontWeight.Bold)
                            )
                        }
                    }
                }
            }
        }

        // 2. Интерактивный симулятор оценок (+5, +4, +3, +2 с весами прямо в карточке)
        items(subjects) { subject ->
            InteractiveGradeCard(subject)
        }

        // 3. Радар контрольных, лабораторных и диктантов
        item {
            NothingCard {
                Text("РАДАР КОНТРОЛЬНЫХ И ЛАБОРАТОРНЫХ", style = NothingTypography.labelSmall, color = NothingPalette.AmberWarn)
                Spacer(Modifier.height(8.dp))
                upcomingTests.forEach { item ->
                    Row(
                        modifier = Modifier.fillMaxWidth().padding(vertical = 5.dp),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Column(modifier = Modifier.weight(1f)) {
                            Text("${item.subject} • ${item.kind}", style = NothingTypography.labelSmall, color = NothingPalette.NothingRed)
                            Text(item.topic, style = NothingTypography.bodyMedium)
                        }
                        Text("ЧЕРЕЗ ${item.daysLeft} ДН.", style = NothingTypography.labelSmall.copy(color = NothingPalette.TextPrimary))
                    }
                }
            }
        }

        // 4. Генератор «Карточки дня» Nothing OS
        item {
            DayCardGeneratorSection()
        }

        // 5. Доп. сервисы МЭШ: Москвёнок, Питание, ЦРТ, Рейтинг
        item {
            NothingCard {
                Text("МЭШ ЭКОСИСТЕМА • МОСКВЁНОК И ЦРТ", style = NothingTypography.labelSmall, color = NothingPalette.MatrixGreen)
                Spacer(Modifier.height(8.dp))
                Text("Карта «Москвёнок»: ${meshExtras.moskvenokBalanceRub} ₽ (${meshExtras.lastSchoolPass})", style = NothingTypography.bodyMedium)
                Text("Столовая: ${meshExtras.todayCafeteriaMenu.joinToString(", ")}", style = NothingTypography.bodyMedium)
                Text("Цифровые тетради (ЦРТ): ${meshExtras.activeWorkbooksCount} активных • ${meshExtras.classRatingPosition}", style = NothingTypography.labelSmall, color = NothingPalette.TextSecondary)
            }
        }
    }
}

@Composable
private fun InteractiveGradeCard(subject: SubjectProgress) {
    val marks = remember { mutableStateListOf<WeightedMark>().apply { addAll(subject.initialMarks) } }
    var activeWeight by remember { mutableStateOf(1) }
    val avg = calcWeightedAvg(marks)

    NothingCard {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(subject.name, style = NothingTypography.titleMedium)
            Text(
                text = formatScore(avg),
                style = NothingTypography.headlineMedium.copy(
                    color = if (avg >= 4.5) NothingPalette.MatrixGreen else NothingPalette.TextPrimary
                )
            )
        }
        Spacer(Modifier.height(6.dp))
        DotProgressBar(
            progress = (avg / 5.0).toFloat(),
            activeColor = if (avg >= 4.5) NothingPalette.MatrixGreen else NothingPalette.NothingRed
        )
        Spacer(Modifier.height(8.dp))

        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            marks.forEach { m ->
                Box(
                    modifier = Modifier
                        .clip(RoundedCornerShape(8.dp))
                        .background(NothingPalette.SurfaceElevated)
                        .border(1.dp, NothingPalette.BorderHairline, RoundedCornerShape(8.dp))
                        .padding(horizontal = 8.dp, vertical = 4.dp)
                ) {
                    Text("${m.value}×${m.weight}", style = NothingTypography.labelSmall.copy(color = NothingPalette.TextPrimary))
                }
            }
        }

        Spacer(Modifier.height(10.dp))

        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically
        ) {
            Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                listOf(1, 2, 3).forEach { w ->
                    Box(
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(if (activeWeight == w) NothingPalette.NothingRed else NothingPalette.Black)
                            .border(1.dp, NothingPalette.BorderHairline, CircleShape)
                            .clickable { activeWeight = w }
                            .padding(horizontal = 8.dp, vertical = 4.dp)
                    ) {
                        Text("×$w", style = NothingTypography.labelSmall.copy(color = NothingPalette.TextPrimary))
                    }
                }
            }

            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                listOf(5, 4, 3, 2).forEach { grade ->
                    Box(
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(NothingPalette.SurfaceElevated)
                            .border(1.dp, NothingPalette.BorderHairline, CircleShape)
                            .clickable {
                                PlatformBridge.playClick()
                                marks.add(WeightedMark(grade, activeWeight))
                            }
                            .padding(horizontal = 9.dp, vertical = 5.dp)
                    ) {
                        Text("+$grade", style = NothingTypography.labelSmall.copy(color = NothingPalette.TextPrimary))
                    }
                }
                Box(
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(NothingPalette.Black)
                        .border(1.dp, NothingPalette.NothingRed, CircleShape)
                        .clickable {
                            marks.clear()
                            marks.addAll(subject.initialMarks)
                        }
                        .padding(horizontal = 8.dp, vertical = 5.dp)
                ) {
                    Text("↺", style = NothingTypography.labelSmall.copy(color = NothingPalette.NothingRed))
                }
            }
        }
    }
}

@Composable
private fun DayCardGeneratorSection() {
    var exported by remember { mutableStateOf(false) }
    val cardText = "СРЕДА • 16 ДЕК | 💧 2 КАПЛИ ДЗ\n08:30 Алгебра (304)\n09:25 Физика [КР] (211)\n10:20 История (108)\n11:25 Информатика (402)"

    NothingCard(accentBorder = true) {
        Text("КАРТОЧКА ДНЯ • NOTHING OS WALLPAPER", style = NothingTypography.labelSmall, color = NothingPalette.NothingRed)
        Spacer(Modifier.height(8.dp))
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(16.dp))
                .background(NothingPalette.Black)
                .border(1.dp, NothingPalette.BorderHairline, RoundedCornerShape(16.dp))
                .padding(14.dp)
        ) {
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                Text("СРЕДА • 16 ДЕК", style = NothingTypography.headlineMedium)
                Text("💧 2 КАПЛИ ДЗ", style = NothingTypography.labelSmall, color = NothingPalette.NothingRed)
            }
            Spacer(Modifier.height(8.dp))
            Text("08:30 — Алгебра (каб. 304)", style = NothingTypography.bodyMedium)
            Text("09:25 — Физика [КР №4] (каб. 211)", style = NothingTypography.bodyMedium, color = NothingPalette.NothingRed)
            Text("10:20 — История (каб. 108)", style = NothingTypography.bodyMedium)
            Text("11:25 — Информатика (каб. 402)", style = NothingTypography.bodyMedium)
            Spacer(Modifier.height(10.dp))
            DotProgressBar(progress = 0.7f)
        }
        Spacer(Modifier.height(10.dp))
        NothingPillButton(
            text = if (exported) "✓ КАРТОЧКА ЭКСПОРТИРОВАНА" else "СОХРАНИТЬ КАРТОЧКУ ДНЯ",
            isPrimary = true,
            modifier = Modifier.fillMaxWidth(),
            onClick = {
                exported = true
                PlatformBridge.onExportDayCardImage(cardText)
                PlatformBridge.pulseGlyph(2)
            }
        )
    }
}

private fun formatScore(value: Double): String {
    val hundredths = (value * 100).roundToInt()
    return "${hundredths / 100}.${(hundredths % 100).toString().padStart(2, '0')}"
}
