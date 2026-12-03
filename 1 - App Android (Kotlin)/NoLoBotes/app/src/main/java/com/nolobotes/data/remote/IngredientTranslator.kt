package com.nolobotes.data.remote

import java.text.Normalizer

/**
 * TheMealDB filtra con nombres de ingrediente en inglés ("chicken_breast"). El usuario escribe en
 * español como en su inventario ("Pechuga de pollo", "Limones"). Cada término del mapa se comprobó
 * contra la API: todos devuelven recetas. Lo que no está en el mapa se envía tal cual.
 */
object IngredientTranslator {
    private val terms = mapOf(
        "pollo" to "chicken", "pechuga de pollo" to "chicken_breast", "carne" to "beef", "res" to "beef",
        "carne de res" to "beef", "carne molida" to "minced_beef", "cerdo" to "pork", "chancho" to "pork",
        "cordero" to "lamb", "pavo" to "turkey", "salmon" to "salmon", "atun" to "tuna", "bacalao" to "cod",
        "pescado" to "white_fish", "langostino" to "prawns", "camaron" to "prawns", "calamar" to "squid",
        "arroz" to "rice", "leche" to "milk", "huevo" to "egg", "queso" to "cheese", "queso fresco" to "queso_fresco",
        "mantequilla" to "butter", "crema de leche" to "cream", "yogur" to "yogurt", "yogurt" to "yogurt",
        "pan" to "bread", "harina" to "flour", "azucar" to "sugar", "fideo" to "spaghetti", "tallarin" to "spaghetti",
        "spaghetti" to "spaghetti", "papa" to "potatoes", "patata" to "potatoes", "camote" to "sweet_potatoes",
        "yuca" to "yuca", "platano de freir" to "plantain", "platano verde" to "plantain", "platano" to "banana",
        "banana" to "banana", "tomate" to "tomato", "cebolla" to "onion", "ajo" to "garlic", "zanahoria" to "carrots",
        "lechuga" to "lettuce", "pepino" to "cucumber", "espinaca" to "spinach", "brocoli" to "broccoli",
        "repollo" to "cabbage", "col" to "cabbage", "zapallo" to "pumpkin", "calabaza" to "pumpkin",
        "zucchini" to "zucchini", "calabacin" to "zucchini", "champinon" to "mushrooms", "hongo" to "mushrooms",
        "arveja" to "peas", "guisante" to "peas", "choclo" to "sweetcorn", "maiz" to "sweetcorn",
        "vainita" to "green_beans", "pimiento" to "red_pepper", "palta" to "avocado", "aguacate" to "avocado",
        "limon" to "lime", "naranja" to "orange", "manzana" to "apples", "fresa" to "strawberries",
        "mango" to "mango", "pina" to "pineapple_chunks", "durazno" to "peaches", "melocoton" to "peaches",
        "lenteja" to "lentils", "garbanzo" to "chickpeas", "frijol" to "kidney_beans", "poroto" to "kidney_beans",
        "frijol negro" to "black_beans", "quinua" to "quinoa", "quinoa" to "quinoa", "avena" to "oats",
        "jamon" to "ham", "tocino" to "bacon", "salchicha" to "sausages", "tofu" to "tofu",
        "culantro" to "coriander", "cilantro" to "coriander", "perejil" to "parsley", "apio" to "celery",
        "berenjena" to "aubergine", "betarraga" to "beetroot", "remolacha" to "beetroot", "miel" to "honey",
        "chocolate" to "dark_chocolate", "leche de coco" to "coconut_milk")

    /** Devuelve el término para la API y si hubo traducción. */
    fun toApi(raw: String): Pair<String, Boolean> {
        val clean = normalize(raw)
        // Prueba la frase completa y luego frases más cortas: "leche evaporada" → "leche".
        val words = clean.split(' ')
        for (size in words.size downTo 1) {
            val phrase = words.take(size).joinToString(" ")
            lookup(phrase)?.let { return it to true }
        }
        // Último intento: cualquier palabra conocida ("jugo de naranja" → "naranja").
        words.firstNotNullOfOrNull { lookup(it) }?.let { return it to true }
        return clean.replace(' ', '_') to false
    }
    private fun lookup(phrase: String): String? = terms[phrase] ?: singular(phrase)?.let { terms[it] }
    /** Plural regular del español aplicado a cada palabra: "tomates" → "tomate", "limones" → "limon". */
    private fun singular(phrase: String): String? {
        val result = phrase.split(' ').joinToString(" ") { w ->
            when {
                w.endsWith("ces") -> w.dropLast(3) + "z"
                w.endsWith("nes") || w.endsWith("les") || w.endsWith("res") -> w.dropLast(2)
                w.endsWith("s") && w.length > 3 -> w.dropLast(1)
                else -> w
            }
        }
        return result.takeIf { it != phrase }
    }
    fun normalize(raw: String): String = Normalizer.normalize(raw.trim().lowercase(), Normalizer.Form.NFD)
        .replace(Regex("\\p{Mn}+"), "").replace(Regex("[^a-z0-9 ]"), " ").replace(Regex("\\s+"), " ").trim()
}
