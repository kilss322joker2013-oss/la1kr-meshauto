package ru.mesh.nothing.feature.cdz

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch
import ru.mesh.nothing.ai.CdzAiEngine
import ru.mesh.nothing.data.*
import ru.mesh.nothing.theme.*

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun CdzPlayerScreen(
    assignment: CdzAssignment,
    repo: MeshAndCdzRepository,
    aiEngine: CdzAiEngine
) {
    val scope = rememberCoroutineScope()
    val answers = remember { mutableStateMapOf<String, CdzUserAnswer>() }
    var activeIndex by remember { mutableStateOf(0) }
    var explainOpenId by remember { mutableStateOf<String?>(null) }
    var showPdfDigest by remember { mutableStateOf(false) }
    var isAiSolving by remember { mutableStateOf(false) }
    var isWhisperActive by remember { mutableStateOf(false) }
    var quickAiBanner by remember { mutableStateOf<String?>(null) }
    var attemptProtocol by remember { mutableStateOf<CdzAttemptProtocol?>(null) }
    var webViewMode by remember { mutableStateOf(false) }

    val question = assignment.questions[activeIndex]

    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(horizontal = 16.dp, vertical = 10.dp)
    ) {
        // Шапка ЦДЗ + переключатель WebView-фоллбэка
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically
        ) {
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = "${assignment.subject.uppercase()} • ${assignment.provider.name}",
                    style = NothingTypography.labelSmall,
                    color = NothingPalette.NothingRed
                )
                Text(assignment.title, style = NothingTypography.titleMedium, maxLines = 1)
            }
            Box(
                modifier = Modifier
                    .clip(CircleShape)
                    .background(NothingPalette.SurfaceElevated)
                    .border(1.dp, NothingPalette.BorderHairline, CircleShape)
                    .clickable { webViewMode = !webViewMode }
                    .padding(horizontal = 10.dp, vertical = 6.dp)
            ) {
                Text(if (webViewMode) "NATIVE" else "WEBVIEW", style = NothingTypography.labelSmall)
            }
        }

        Spacer(Modifier.height(8.dp))
        DotProgressBar(
            progress = (activeIndex + 1).toFloat() / assignment.questions.size,
            totalDots = assignment.questions.size
        )
        Spacer(Modifier.height(10.dp))

        // Панель ИИ: Авто-ЦДЗ, Выжимка параграфа 10с, Скан со Стены, Голосовой ввод шёпотом
        FlowRow(
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            NothingPillButton(
                text = if (isAiSolving) "РЕШАЮ..." else "⚡ АВТО-ЦДЗ",
                isPrimary = true,
                onClick = {
                    scope.launch {
                        isAiSolving = true
                        answers.putAll(aiEngine.autoSolveAssignment(assignment))
                        isAiSolving = false
                        PlatformBridge.pulseGlyph(2)
                    }
                }
            )
            NothingPillButton(
                text = "📄 ВЫЖИМКА 10С",
                isPrimary = false,
                onClick = { showPdfDigest = !showPdfDigest }
            )
            NothingPillButton(
                text = "📷 СКАН СО СТЕНЫ",
                isPrimary = false,
                onClick = {
                    PlatformBridge.onOpenWallCameraOcr { recognized ->
                        quickAiBanner = recognized
                        PlatformBridge.pulseGlyph(1)
                    }
                }
            )
            Box(
                modifier = Modifier
                    .clip(CircleShape)
                    .background(if (isWhisperActive) NothingPalette.NothingRed else NothingPalette.SurfaceElevated)
                    .border(1.dp, NothingPalette.BorderHairline, CircleShape)
                    .pointerInput(Unit) {
                        detectTapGestures(
                            onPress = {
                                isWhisperActive = true
                                PlatformBridge.onWhisperTranscribe(true) {}
                                tryAwaitRelease()
                                isWhisperActive = false
                                PlatformBridge.onWhisperTranscribe(false) { spoken ->
                                    scope.launch {
                                        val reply = aiEngine.answerWhisperQuestion(spoken)
                                        quickAiBanner = "🎙 «$spoken» → $reply"
                                    }
                                }
                            }
                        )
                    }
                    .padding(horizontal = 14.dp, vertical = 9.dp)
            ) {
                Text(
                    text = if (isWhisperActive) "● СЛУШАЮ ШЁПОТ..." else "🎙 ШЁПОТ (ЗАЖМИ)",
                    style = NothingTypography.labelSmall.copy(
                        color = NothingPalette.TextPrimary,
                        fontWeight = FontWeight.Bold
                    )
                )
            }
        }

        // Плашка ответа Сканера со Стены или Голосового шёпота
        quickAiBanner?.let { text ->
            Spacer(Modifier.height(10.dp))
            NothingCard(accentBorder = true) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(text, style = NothingTypography.bodyMedium, modifier = Modifier.weight(1f))
                    Text(
                        text = "✕",
                        color = NothingPalette.TextSecondary,
                        modifier = Modifier.clickable { quickAiBanner = null }.padding(start = 8.dp)
                    )
                }
            }
        }

        // Карточка «Выжимка параграфа за 10 секунд»
        AnimatedVisibility(visible = showPdfDigest) {
            val digest = remember(assignment.id) { aiEngine.summarizePdfParagraph(assignment.attachedPdfText) }
            NothingCard(modifier = Modifier.padding(top = 10.dp), accentBorder = true) {
                Text("ВЫЖИМКА ПАРАГРАФА • 5 ТЕЗИСОВ", style = NothingTypography.labelSmall, color = NothingPalette.NothingRed)
                Spacer(Modifier.height(6.dp))
                digest.theses.forEachIndexed { i, item ->
                    Text("${i + 1}. $item", style = NothingTypography.bodyMedium, modifier = Modifier.padding(vertical = 2.dp))
                }
                Spacer(Modifier.height(6.dp))
                Text("ДАТЫ: ${digest.keyDates.joinToString(" | ")}", style = NothingTypography.labelSmall, color = NothingPalette.AmberWarn)
                Text("ТЕРМИНЫ: ${digest.keyTerms.joinToString(" • ")}", style = NothingTypography.labelSmall, color = NothingPalette.MatrixGreen)
            }
        }

        Spacer(Modifier.height(10.dp))

        if (webViewMode) {
            NothingCard(modifier = Modifier.weight(1f)) {
                Text("РЕЗЕРВНЫЙ WKWEBVIEW + JS-ИНЪЕКЦИИ", style = NothingTypography.labelSmall, color = NothingPalette.AmberWarn)
                Spacer(Modifier.height(8.dp))
                Text(
                    "Cookies проброшены (${repo.cookieJar.asHeader()}). Используется для нестандартных симуляторов МЭШ.",
                    style = NothingTypography.bodyMedium
                )
            }
        } else {
            LazyColumn(
                modifier = Modifier.weight(1f),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                item {
                    val isQuestionCorrect = attemptProtocol?.questionStatus?.get(question.id)
                    NothingCard(accentBorder = isQuestionCorrect == false) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween
                        ) {
                            Text("ЗАДАНИЕ ${question.number}/${assignment.questions.size} • ${question.topicTag}", style = NothingTypography.labelSmall)
                            Text(
                                text = if (explainOpenId == question.id) "СКРЫТЬ ЛОГИКУ ▲" else "ОБЪЯСНИ НА ПАЛЬЦАХ ▼",
                                style = NothingTypography.labelSmall.copy(color = NothingPalette.NothingRed),
                                modifier = Modifier.clickable {
                                    explainOpenId = if (explainOpenId == question.id) null else question.id
                                }
                            )
                        }

                        Spacer(Modifier.height(10.dp))
                        Text(question.prompt, style = NothingTypography.titleMedium)
                        Spacer(Modifier.height(12.dp))

                        QuestionBodyRenderer(
                            question = question,
                            answer = answers[question.id],
                            onAnswerChange = { answers[question.id] = it }
                        )

                        // Разбор ошибок после сдачи ЦДЗ
                        if (isQuestionCorrect != null) {
                            Spacer(Modifier.height(10.dp))
                            Text(
                                text = if (isQuestionCorrect) "✓ ВЕРНО" else "✕ ОШИБКА • Эталон: ${attemptProtocol?.correctHints?.get(question.id)}",
                                style = NothingTypography.labelSmall,
                                color = if (isQuestionCorrect) NothingPalette.MatrixGreen else NothingPalette.NothingRed
                            )
                        }

                        // Скрытый блок «Объясни на пальцах» в 3 строки
                        AnimatedVisibility(visible = explainOpenId == question.id) {
                            val exp = remember(question.id) { aiEngine.explainOnFingers(question) }
                            Column(
                                modifier = Modifier
                                    .padding(top = 12.dp)
                                    .clip(RoundedCornerShape(14.dp))
                                    .background(NothingPalette.Black)
                                    .border(1.dp, NothingPalette.NothingRed, RoundedCornerShape(14.dp))
                                    .padding(12.dp)
                            ) {
                                Text(exp.shortVerdict, style = NothingTypography.labelSmall, color = NothingPalette.MatrixGreen)
                                Spacer(Modifier.height(4.dp))
                                exp.lines.forEach { line ->
                                    Text(line, style = NothingTypography.bodyMedium, modifier = Modifier.padding(vertical = 2.dp))
                                }
                            }
                        }
                    }
                }

                attemptProtocol?.let { protocol ->
                    item {
                        NothingCard(accentBorder = true) {
                            Text("ПРОТОКОЛ ПРОВЕРКИ ЦДЗ", style = NothingTypography.labelSmall, color = NothingPalette.MatrixGreen)
                            Text("Итог: ${protocol.score} из ${protocol.maxScore} баллов", style = NothingTypography.headlineMedium)
                        }
                    }
                }
            }
        }

        Spacer(Modifier.height(10.dp))

        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween
        ) {
            NothingPillButton("← НАЗАД", isPrimary = false, onClick = { if (activeIndex > 0) activeIndex-- })
            if (activeIndex < assignment.questions.lastIndex) {
                NothingPillButton("ДАЛЕЕ →", isPrimary = true, onClick = { activeIndex++ })
            } else {
                NothingPillButton(
                    text = "СДАТЬ ЦДЗ ✓",
                    isPrimary = true,
                    onClick = {
                        scope.launch {
                            attemptProtocol = repo.submitCdzAndFetchProtocol(assignment, answers)
                            PlatformBridge.pulseGlyph(3)
                        }
                    }
                )
            }
        }
    }
}

@Composable
private fun QuestionBodyRenderer(
    question: CdzQuestion,
    answer: CdzUserAnswer?,
    onAnswerChange: (CdzUserAnswer) -> Unit
) {
    when (question) {
        is CdzQuestion.SingleChoice -> {
            val selected = (answer as? CdzUserAnswer.Single)?.optionId
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                question.options.forEach { (id, text) ->
                    val active = selected == id
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(14.dp))
                            .background(if (active) NothingPalette.NothingRed.copy(alpha = 0.2f) else NothingPalette.SurfaceElevated)
                            .border(1.dp, if (active) NothingPalette.NothingRed else NothingPalette.BorderHairline, RoundedCornerShape(14.dp))
                            .clickable { onAnswerChange(CdzUserAnswer.Single(id)) }
                            .padding(12.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(if (active) "◉" else "○", fontFamily = FontFamily.Monospace, color = NothingPalette.NothingRed)
                        Spacer(Modifier.width(10.dp))
                        Text(text, style = NothingTypography.bodyMedium)
                    }
                }
            }
        }

        is CdzQuestion.MultipleChoice -> {
            val selected = (answer as? CdzUserAnswer.Multiple)?.optionIds.orEmpty()
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                question.options.forEach { (id, text) ->
                    val checked = id in selected
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(14.dp))
                            .background(if (checked) NothingPalette.NothingRed.copy(alpha = 0.2f) else NothingPalette.SurfaceElevated)
                            .border(1.dp, if (checked) NothingPalette.NothingRed else NothingPalette.BorderHairline, RoundedCornerShape(14.dp))
                            .clickable {
                                onAnswerChange(CdzUserAnswer.Multiple(if (checked) selected - id else selected + id))
                            }
                            .padding(12.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(if (checked) "[■]" else "[ ]", fontFamily = FontFamily.Monospace, color = NothingPalette.NothingRed)
                        Spacer(Modifier.width(10.dp))
                        Text(text, style = NothingTypography.bodyMedium)
                    }
                }
            }
        }

        is CdzQuestion.GapText -> {
            val values = (answer as? CdzUserAnswer.Gaps)?.values ?: List(question.gapsCount) { "" }
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                question.segments.forEachIndexed { idx, segment ->
                    Text(segment, style = NothingTypography.bodyMedium)
                    if (idx < question.gapsCount) {
                        OutlinedTextField(
                            value = values.getOrElse(idx) { "" },
                            onValueChange = { input ->
                                val next = values.toMutableList().apply { this[idx] = input }
                                onAnswerChange(CdzUserAnswer.Gaps(next))
                            },
                            singleLine = true,
                            placeholder = { Text("Пропуск #${idx + 1}", style = NothingTypography.labelSmall) },
                            modifier = Modifier.fillMaxWidth()
                        )
                    }
                }
            }
        }

        is CdzQuestion.InlineChoice -> {
            val selected = (answer as? CdzUserAnswer.Inline)?.selectedIndices ?: List(question.dropdownOptions.size) { -1 }
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                question.segments.forEachIndexed { idx, segment ->
                    Text(segment, style = NothingTypography.bodyMedium)
                    if (idx < question.dropdownOptions.size) {
                        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            question.dropdownOptions[idx].forEachIndexed { optIdx, optText ->
                                val active = selected.getOrNull(idx) == optIdx
                                Box(
                                    modifier = Modifier
                                        .clip(CircleShape)
                                        .background(if (active) NothingPalette.NothingRed else NothingPalette.SurfaceElevated)
                                        .border(1.dp, NothingPalette.BorderHairline, CircleShape)
                                        .clickable {
                                            val next = selected.toMutableList().apply { this[idx] = optIdx }
                                            onAnswerChange(CdzUserAnswer.Inline(next))
                                        }
                                        .padding(horizontal = 10.dp, vertical = 6.dp)
                                ) {
                                    Text(optText, style = NothingTypography.labelSmall.copy(color = NothingPalette.TextPrimary))
                                }
                            }
                        }
                    }
                }
            }
        }

        is CdzQuestion.MatchPairs -> {
            val mapping = (answer as? CdzUserAnswer.Match)?.mapping.orEmpty()
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                question.leftItems.forEachIndexed { lIdx, lText ->
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(14.dp))
                            .background(NothingPalette.SurfaceElevated)
                            .padding(10.dp)
                    ) {
                        Text("${lIdx + 1}. $lText", style = NothingTypography.bodyMedium, fontWeight = FontWeight.Bold)
                        Spacer(Modifier.height(6.dp))
                        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            question.rightItems.forEachIndexed { rIdx, rText ->
                                val active = mapping[lIdx] == rIdx
                                Box(
                                    modifier = Modifier
                                        .clip(CircleShape)
                                        .background(if (active) NothingPalette.NothingRed else NothingPalette.Black)
                                        .border(1.dp, NothingPalette.BorderHairline, CircleShape)
                                        .clickable { onAnswerChange(CdzUserAnswer.Match(mapping + (lIdx to rIdx))) }
                                        .padding(horizontal = 10.dp, vertical = 5.dp)
                                ) {
                                    Text(rText, style = NothingTypography.labelSmall.copy(color = NothingPalette.TextPrimary))
                                }
                            }
                        }
                    }
                }
            }
        }

        is CdzQuestion.TableGrid -> {
            val checked = (answer as? CdzUserAnswer.Table)?.checkedCells.orEmpty()
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Row(modifier = Modifier.fillMaxWidth()) {
                    Spacer(Modifier.weight(1.2f))
                    question.colHeaders.forEach { Text(it, style = NothingTypography.labelSmall, modifier = Modifier.weight(1f)) }
                }
                question.rowHeaders.forEachIndexed { rIdx, rTitle ->
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(12.dp))
                            .background(NothingPalette.SurfaceElevated)
                            .padding(10.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(rTitle, style = NothingTypography.bodyMedium, modifier = Modifier.weight(1.2f))
                        question.colHeaders.indices.forEach { cIdx ->
                            val cell = rIdx to cIdx
                            val isChecked = cell in checked
                            Box(
                                modifier = Modifier.weight(1f).clickable {
                                    onAnswerChange(CdzUserAnswer.Table(if (isChecked) checked - cell else checked + cell))
                                },
                                contentAlignment = Alignment.Center
                            ) {
                                Text(if (isChecked) "■" else "□", fontSize = 18.sp, color = if (isChecked) NothingPalette.NothingRed else NothingPalette.TextSecondary)
                            }
                        }
                    }
                }
            }
        }
    }
}
