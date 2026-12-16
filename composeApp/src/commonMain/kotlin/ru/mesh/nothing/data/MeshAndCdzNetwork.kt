package ru.mesh.nothing.data

import io.ktor.client.*
import io.ktor.client.call.*
import io.ktor.client.plugins.contentnegotiation.*
import io.ktor.client.request.*
import io.ktor.http.*
import io.ktor.serialization.kotlinx.json.*
import kotlinx.coroutines.delay
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

@Serializable
data class CdzSubmissionPayload(
    val attemptId: String,
    val answersJson: Map<String, String>
)

@Serializable
data class CdzAttemptProtocol(
    val score: Int,
    val maxScore: Int,
    val questionStatus: Map<String, Boolean>,
    val correctHints: Map<String, String>
)

@Serializable
data class MeshExtraSummary(
    val moskvenokBalanceRub: Double,
    val lastSchoolPass: String,
    val todayCafeteriaMenu: List<String>,
    val activeWorkbooksCount: Int,
    val classRatingPosition: String
)

enum class CdzProvider { MESH_NATIVE, FIZIKON_API, WEBVIEW_FALLBACK }

sealed interface CdzQuestion {
    val id: String
    val number: Int
    val prompt: String
    val topicTag: String

    data class SingleChoice(
        override val id: String,
        override val number: Int,
        override val prompt: String,
        override val topicTag: String,
        val options: List<Pair<String, String>>
    ) : CdzQuestion

    data class MultipleChoice(
        override val id: String,
        override val number: Int,
        override val prompt: String,
        override val topicTag: String,
        val options: List<Pair<String, String>>
    ) : CdzQuestion

    data class GapText(
        override val id: String,
        override val number: Int,
        override val prompt: String,
        override val topicTag: String,
        val segments: List<String>,
        val gapsCount: Int
    ) : CdzQuestion

    data class InlineChoice(
        override val id: String,
        override val number: Int,
        override val prompt: String,
        override val topicTag: String,
        val segments: List<String>,
        val dropdownOptions: List<List<String>>
    ) : CdzQuestion

    data class MatchPairs(
        override val id: String,
        override val number: Int,
        override val prompt: String,
        override val topicTag: String,
        val leftItems: List<String>,
        val rightItems: List<String>
    ) : CdzQuestion

    data class TableGrid(
        override val id: String,
        override val number: Int,
        override val prompt: String,
        override val topicTag: String,
        val rowHeaders: List<String>,
        val colHeaders: List<String>
    ) : CdzQuestion
}

sealed interface CdzUserAnswer {
    data class Single(val optionId: String) : CdzUserAnswer
    data class Multiple(val optionIds: Set<String>) : CdzUserAnswer
    data class Gaps(val values: List<String>) : CdzUserAnswer
    data class Inline(val selectedIndices: List<Int>) : CdzUserAnswer
    data class Match(val mapping: Map<Int, Int>) : CdzUserAnswer
    data class Table(val checkedCells: Set<Pair<Int, Int>>) : CdzUserAnswer
}

data class CdzAssignment(
    val id: String,
    val title: String,
    val subject: String,
    val provider: CdzProvider,
    val attachedPdfText: String,
    val questions: List<CdzQuestion>
)

class CdzCookieJar {
    private val cookies = mutableMapOf<String, String>()
    fun putAll(entries: Map<String, String>) { cookies.putAll(entries) }
    fun asHeader(): String = cookies.entries.joinToString("; ") { "${it.key}=${it.value}" }
    fun isReady(): Boolean = cookies.containsKey("cdz_sid")
}

class MeshAndCdzRepository {
    val cookieJar = CdzCookieJar()

    private val httpClient = HttpClient {
        install(ContentNegotiation) {
            json(Json { ignoreUnknownKeys = true; isLenient = true })
        }
    }

    suspend fun bootstrapSession(meshBearerToken: String): Boolean {
        // Обмен основного Bearer-токена МЭШ на сессионные cookies ЦДЗ и «Физикона»
        delay(100)
        cookieJar.putAll(
            mapOf(
                "cdz_sid" to "sid_${meshBearerToken.take(8)}",
                "fizikon_auth" to "fk_${meshBearerToken.hashCode()}",
                "aupd_token" to meshBearerToken
            )
        )
        return cookieJar.isReady()
    }

    suspend fun loginWithQrToken(qrPayload: String): String {
        delay(150)
        val token = "mesh_qr_${qrPayload.hashCode()}"
        bootstrapSession(token)
        return token
    }

    fun fetchActiveCdz(): CdzAssignment = CdzAssignment(
        id = "cdz_90421",
        title = "КР №4: Электромагнитная индукция",
        subject = "Физика",
        provider = CdzProvider.FIZIKON_API,
        attachedPdfText = "§42. Явление электромагнитной индукции открыто Майклом Фарадеем в 1831 году. " +
            "Магнитный поток Ф = B·S·cos(α) измеряется в Веберах (Вб). " +
            "Согласно правилу Ленца (1833 г.), индукционный ток направлен так, чтобы противодействовать изменению магнитного потока. " +
            "ЭДС индукции равна скорости изменения магнитного потока со знаком минус: E = -ΔФ/Δt.",
        questions = listOf(
            CdzQuestion.SingleChoice(
                id = "q1", number = 1,
                prompt = "В каких единицах СИ измеряется магнитный поток Ф?",
                topicTag = "МАГНЕТИЗМ",
                options = listOf("a" to "Тесла (Тл)", "b" to "Вебер (Вб)", "c" to "Генри (Гн)", "d" to "Фарад (Ф)")
            ),
            CdzQuestion.MultipleChoice(
                id = "q2", number = 2,
                prompt = "Выберите все способы, которыми можно вызвать индукционный ток в замкнутой катушке:",
                topicTag = "ОПЫТЫ ФАРАДЕЯ",
                options = listOf(
                    "a" to "Вдвигать постоянный магнит внутрь катушки",
                    "b" to "Держать магнит неподвижно внутри катушки",
                    "c" to "Вращать катушку в однородном магнитном поле",
                    "d" to "Менять силу тока в соседней катушке"
                )
            ),
            CdzQuestion.GapText(
                id = "q3", number = 3,
                prompt = "Заполните пропуски в формулировке закона Фарадея:",
                topicTag = "ЗАКОН ФАРАДЕЯ",
                segments = listOf("ЭДС индукции в контуре пропорциональна скорости изменения ", " и измеряется в ", "."),
                gapsCount = 2
            ),
            CdzQuestion.InlineChoice(
                id = "q4", number = 4,
                prompt = "Дополните утверждение по правилу Ленца:",
                topicTag = "ПРАВИЛО ЛЕНЦА",
                segments = listOf("При приближении северного полюса магнита индукционный ток ", " росту потока, и кольцо ", " от магнита."),
                dropdownOptions = listOf(
                    listOf("усиливает", "препятствует", "не влияет на"),
                    listOf("притягивается", "отталкивается", "покоится")
                )
            ),
            CdzQuestion.MatchPairs(
                id = "q5", number = 5,
                prompt = "Сопоставьте физическую величину и её расчётную формулу:",
                topicTag = "ФОРМУЛЫ",
                leftItems = listOf("Магнитный поток", "ЭДС индукции", "Энергия магнитного поля"),
                rightItems = listOf("L·I² / 2", "B·S·cos(α)", "-ΔФ / Δt")
            ),
            CdzQuestion.TableGrid(
                id = "q6", number = 6,
                prompt = "Отметьте в таблице, как изменится модуль ЭДС индукции:",
                topicTag = "АНАЛИЗ",
                rowHeaders = listOf("Скорость ΔФ/Δt ×2", "Площадь контура ÷2"),
                colHeaders = listOf("Увеличится", "Уменьшится", "Не изменится")
            )
        )
    )

    suspend fun submitCdzAndFetchProtocol(
        assignment: CdzAssignment,
        answers: Map<String, CdzUserAnswer>
    ): CdzAttemptProtocol {
        delay(220)
        val q1Ok = (answers["q1"] as? CdzUserAnswer.Single)?.optionId == "b"
        val q2Ok = (answers["q2"] as? CdzUserAnswer.Multiple)?.optionIds == setOf("a", "c", "d")
        val gaps = (answers["q3"] as? CdzUserAnswer.Gaps)?.values.orEmpty()
        val q3Ok = gaps.getOrNull(0)?.contains("поток", ignoreCase = true) == true &&
            gaps.getOrNull(1)?.contains("вольт", ignoreCase = true) == true
        val q4Ok = (answers["q4"] as? CdzUserAnswer.Inline)?.selectedIndices == listOf(1, 1)
        val q5Ok = (answers["q5"] as? CdzUserAnswer.Match)?.mapping == mapOf(0 to 1, 1 to 2, 2 to 0)
        val q6Ok = (answers["q6"] as? CdzUserAnswer.Table)?.checkedCells == setOf(0 to 0, 1 to 1)

        val statuses = mapOf(
            "q1" to q1Ok, "q2" to q2Ok, "q3" to q3Ok,
            "q4" to q4Ok, "q5" to q5Ok, "q6" to q6Ok
        )
        val hints = mapOf(
            "q1" to "Вебер (Вб)",
            "q2" to "Варианты 1, 3, 4 (нужно изменение потока)",
            "q3" to "магнитного потока / Вольтах",
            "q4" to "препятствует / отталкивается",
            "q5" to "1→B·S·cos(α), 2→-ΔФ/Δt, 3→L·I²/2",
            "q6" to "Увеличится / Уменьшится"
        )
        return CdzAttemptProtocol(
            score = statuses.values.count { it },
            maxScore = assignment.questions.size,
            questionStatus = statuses,
            correctHints = hints
        )
    }

    fun fetchMeshExtras(): MeshExtraSummary = MeshExtraSummary(
        moskvenokBalanceRub = 640.50,
        lastSchoolPass = "Вход в корпус №1 • 08:19",
        todayCafeteriaMenu = listOf("Суп куриный с лапшой", "Котлета по-киевски + гречка", "Компот из сухофруктов"),
        activeWorkbooksCount = 3,
        classRatingPosition = "ТОП-4 в классе (ср. балл 4.68)"
    )
}
