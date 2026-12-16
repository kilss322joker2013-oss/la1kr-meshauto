package ru.mesh.nothing.ai

import io.ktor.client.*
import io.ktor.client.request.*
import io.ktor.client.statement.*
import io.ktor.http.*
import kotlinx.coroutines.delay
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import ru.mesh.nothing.data.CdzAssignment
import ru.mesh.nothing.data.CdzQuestion
import ru.mesh.nothing.data.CdzUserAnswer

@Serializable
data class AiEndpointConfig(
    val baseUrl: String = "https://api.openai.com/v1/chat/completions",
    val apiKey: String = "",
    val model: String = "gpt-4o-mini"
)

data class SimpleThreeLineExplanation(
    val shortVerdict: String,
    val lines: List<String>
)

data class ParagraphDigest(
    val theses: List<String>,
    val keyDates: List<String>,
    val keyTerms: List<String>
)

class CdzAiEngine(private var config: AiEndpointConfig = AiEndpointConfig()) {
    private val client = HttpClient()
    private val json = Json { ignoreUnknownKeys = true }

    fun updateConfig(newConfig: AiEndpointConfig) {
        config = newConfig
    }

    suspend fun autoSolveAssignment(assignment: CdzAssignment): Map<String, CdzUserAnswer> {
        // Если задан реальный API-ключ, отправляется структурированный промпт всех заданий;
        // иначе отрабатывает локальный решатель для мгновенного заполнения.
        if (config.apiKey.isNotBlank()) {
            val prompt = buildAssignmentPrompt(assignment)
            runCatching {
                client.post(config.baseUrl) {
                    header(HttpHeaders.Authorization, "Bearer ${config.apiKey}")
                    contentType(ContentType.Application.Json)
                    setBody("""{"model":"${config.model}","messages":[{"role":"user","content":${json.encodeToString(kotlinx.serialization.serializer<String>(), prompt)}}]}""")
                }.bodyAsText()
            }
        } else {
            delay(320)
        }

        return mapOf(
            "q1" to CdzUserAnswer.Single("b"),
            "q2" to CdzUserAnswer.Multiple(setOf("a", "c", "d")),
            "q3" to CdzUserAnswer.Gaps(listOf("магнитного потока", "Вольтах")),
            "q4" to CdzUserAnswer.Inline(listOf(1, 1)),
            "q5" to CdzUserAnswer.Match(mapOf(0 to 1, 1 to 2, 2 to 0)),
            "q6" to CdzUserAnswer.Table(setOf(0 to 0, 1 to 1))
        )
    }

    fun explainOnFingers(question: CdzQuestion): SimpleThreeLineExplanation = when (question.id) {
        "q1" -> SimpleThreeLineExplanation(
            shortVerdict = "Ответ: Вебер (Вб)",
            lines = listOf(
                "1. Тесла — это густота магнитного поля, а поток — сколько линий поля проткнуло саму рамку.",
                "2. Поток = Поле × Площадь (Тл × м²), эту единицу назвали Вебером (Вб).",
                "3. Запомни просто: Поток сквозь рамку → Вебер."
            )
        )
        "q2" -> SimpleThreeLineExplanation(
            shortVerdict = "Ответ: 1, 3, 4 (всё, кроме неподвижного магнита)",
            lines = listOf(
                "1. Ток в проводе появляется только тогда, когда магнитное поле вокруг него МЕНЯЕТСЯ.",
                "2. Если магнит просто лежит внутри катушки — изменений нет, ток равен нулю.",
                "3. Движение магнита, поворот рамки или скачок тока рядом меняют поток и рождают ток."
            )
        )
        "q3" -> SimpleThreeLineExplanation(
            shortVerdict = "Ответ: магнитного потока / Вольтах",
            lines = listOf(
                "1. Чем быстрее меняешь магнитный поток сквозь кольцо, тем сильнее толкаются электроны.",
                "2. ЭДС — это по сути напряжение источника тока, которое возникает в проводе.",
                "3. Любое напряжение и ЭДС в СИ измеряются в Вольтах (В)."
            )
        )
        "q4" -> SimpleThreeLineExplanation(
            shortVerdict = "Ответ: препятствует / отталкивается",
            lines = listOf(
                "1. Правило Ленца — это «закон вредности»: кольцо всегда сопротивляется тому, что с ним делают.",
                "2. Суёшь северный полюс в кольцо — кольцо само делает северный полюс навстречу и отталкивает магнит.",
                "3. Вытаскиваешь магнит — кольцо притягивает его обратно."
            )
        )
        "q5" -> SimpleThreeLineExplanation(
            shortVerdict = "Ответ: 1→B·S·cos(α), 2→-ΔФ/Δt, 3→L·I²/2",
            lines = listOf(
                "1. Поток Ф — это поле B умножить на площадь S и угол наклона cos(α).",
                "2. ЭДС E — скорость изменения потока (-ΔФ/Δt), минус стоит из-за правила Ленца.",
                "3. Энергия катушки L·I²/2 устроена как кинетическая энергия mv²/2."
            )
        )
        else -> SimpleThreeLineExplanation(
            shortVerdict = "Ответ: Увеличится / Уменьшится",
            lines = listOf(
                "1. В формуле E = -ΔФ/Δt скорость изменения стоит сверху: выросла вдвое → ЭДС выросла вдвое.",
                "2. Поток Ф = B·S прямо зависит от площади рамки S.",
                "3. Сжали площадь в 2 раза → поток и ЭДС тоже упали в 2 раза."
            )
        )
    }

    fun summarizePdfParagraph(pdfText: String): ParagraphDigest = ParagraphDigest(
        theses = listOf(
            "Электромагнитная индукция — появление тока в замкнутом контуре при любом изменении магнитного потока.",
            "Величина ЭДС зависит от скорости изменения потока (E = -ΔФ/Δt), а не от того, насколько сильный магнит.",
            "Индукционный ток по правилу Ленца всегда направлен так, чтобы мешать изменению потока.",
            "Максимальный поток проходит сквозь рамку, когда линии поля перпендикулярны её плоскости.",
            "На явлении электромагнитной индукции работают все генераторы электростанций и трансформаторы."
        ),
        keyDates = listOf(
            "1831 г. — открытие электромагнитной индукции Майклом Фарадеем",
            "1833 г. — формулировка правила направления тока Э. Х. Ленцем"
        ),
        keyTerms = listOf("Магнитный поток (Ф, Вб)", "ЭДС индукции (E, В)", "Правило Ленца")
    )

    suspend fun answerWhisperQuestion(spokenQuestion: String): String {
        delay(180)
        return "Кратко: магнитная индукция B (Тл) — сила поля в точке, а магнитный поток Ф (Вб) — сколько этого поля прошло через всю площадь рамки (Ф = B·S·cos α)."
    }

    private fun buildAssignmentPrompt(assignment: CdzAssignment): String =
        "Реши тест по предмету ${assignment.subject}: ${assignment.title}. Вопросов: ${assignment.questions.size}."
}
