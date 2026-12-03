/// TheMealDB filtra con nombres de ingrediente en inglés ("chicken_breast"),
/// pero la familia escribe en español y como lo tiene en su inventario
/// ("Pechuga de pollo", "Limones"). Esta tabla hace la traducción.
///
/// Es la misma de la app Kotlin (IngredientTranslator.kt): cada término se
/// comprobó contra la API y todos devuelven recetas. Lo que no está en la
/// tabla se envía tal cual, porque muchos nombres coinciden en los dos
/// idiomas ("tofu", "quinoa") y el servicio los reconoce igual.
library;

const _terminos = <String, String>{
  'pollo': 'chicken',
  'pechuga de pollo': 'chicken_breast',
  'carne': 'beef',
  'res': 'beef',
  'carne de res': 'beef',
  'carne molida': 'minced_beef',
  'cerdo': 'pork',
  'chancho': 'pork',
  'cordero': 'lamb',
  'pavo': 'turkey',
  'salmon': 'salmon',
  'atun': 'tuna',
  'bacalao': 'cod',
  'pescado': 'white_fish',
  'langostino': 'prawns',
  'camaron': 'prawns',
  'calamar': 'squid',
  'arroz': 'rice',
  'leche': 'milk',
  'huevo': 'egg',
  'queso': 'cheese',
  'queso fresco': 'queso_fresco',
  'mantequilla': 'butter',
  'crema de leche': 'cream',
  'yogur': 'yogurt',
  'yogurt': 'yogurt',
  'pan': 'bread',
  'harina': 'flour',
  'azucar': 'sugar',
  'fideo': 'spaghetti',
  'tallarin': 'spaghetti',
  'spaghetti': 'spaghetti',
  'papa': 'potatoes',
  'patata': 'potatoes',
  'camote': 'sweet_potatoes',
  'yuca': 'yuca',
  'platano de freir': 'plantain',
  'platano verde': 'plantain',
  'platano': 'banana',
  'banana': 'banana',
  'tomate': 'tomato',
  'cebolla': 'onion',
  'ajo': 'garlic',
  'zanahoria': 'carrots',
  'lechuga': 'lettuce',
  'pepino': 'cucumber',
  'espinaca': 'spinach',
  'brocoli': 'broccoli',
  'repollo': 'cabbage',
  'col': 'cabbage',
  'zapallo': 'pumpkin',
  'calabaza': 'pumpkin',
  'zucchini': 'zucchini',
  'calabacin': 'zucchini',
  'champinon': 'mushrooms',
  'hongo': 'mushrooms',
  'arveja': 'peas',
  'guisante': 'peas',
  'choclo': 'sweetcorn',
  'maiz': 'sweetcorn',
  'vainita': 'green_beans',
  'pimiento': 'red_pepper',
  'palta': 'avocado',
  'aguacate': 'avocado',
  'limon': 'lime',
  'naranja': 'orange',
  'manzana': 'apples',
  'fresa': 'strawberries',
  'mango': 'mango',
  'pina': 'pineapple_chunks',
  'durazno': 'peaches',
  'melocoton': 'peaches',
  'lenteja': 'lentils',
  'garbanzo': 'chickpeas',
  'frijol': 'kidney_beans',
  'poroto': 'kidney_beans',
  'frijol negro': 'black_beans',
  'quinua': 'quinoa',
  'quinoa': 'quinoa',
  'avena': 'oats',
  'jamon': 'ham',
  'tocino': 'bacon',
  'salchicha': 'sausages',
  'tofu': 'tofu',
  'culantro': 'coriander',
  'cilantro': 'coriander',
  'perejil': 'parsley',
  'apio': 'celery',
  'berenjena': 'aubergine',
  'betarraga': 'beetroot',
  'remolacha': 'beetroot',
  'miel': 'honey',
  'chocolate': 'dark_chocolate',
  'leche de coco': 'coconut_milk',
};

/// Resultado de traducir: el término que se le pide a la API y si la tabla lo
/// reconoció. La pantalla usa [traducido] para explicar qué se buscó.
class TerminoBuscado {
  final String termino;
  final bool traducido;
  const TerminoBuscado(this.termino, {required this.traducido});
}

/// Convierte lo que escribió la familia en el término de la API.
TerminoBuscado terminoParaApi(String crudo) {
  final limpio = normalizarIngrediente(crudo);
  if (limpio.isEmpty) return const TerminoBuscado('', traducido: false);
  final palabras = limpio.split(' ');
  // Prueba la frase completa y luego frases más cortas: de "leche evaporada"
  // se queda con "leche".
  for (var largo = palabras.length; largo >= 1; largo--) {
    final frase = palabras.take(largo).join(' ');
    final encontrado = _buscar(frase);
    if (encontrado != null) return TerminoBuscado(encontrado, traducido: true);
  }
  // Último intento: cualquier palabra conocida (de "jugo de naranja", naranja).
  for (final palabra in palabras) {
    final encontrado = _buscar(palabra);
    if (encontrado != null) return TerminoBuscado(encontrado, traducido: true);
  }
  return TerminoBuscado(limpio.replaceAll(' ', '_'), traducido: false);
}

String? _buscar(String frase) {
  final directo = _terminos[frase];
  if (directo != null) return directo;
  final singular = _singular(frase);
  return singular == null ? null : _terminos[singular];
}

/// Plural regular del español, palabra por palabra: de "tomates" sale
/// "tomate" y de "limones", "limon". Devuelve null si no cambió nada.
String? _singular(String frase) {
  final resultado = frase
      .split(' ')
      .map((p) {
        if (p.endsWith('ces')) return '${p.substring(0, p.length - 3)}z';
        if (p.endsWith('nes') || p.endsWith('les') || p.endsWith('res')) {
          return p.substring(0, p.length - 2);
        }
        if (p.endsWith('s') && p.length > 3) {
          return p.substring(0, p.length - 1);
        }
        return p;
      })
      .join(' ');
  return resultado == frase ? null : resultado;
}

/// Minúsculas, sin tildes y sin signos: de "Pechuga de Pollo" sale
/// "pechuga de pollo".
String normalizarIngrediente(String crudo) {
  final minusculas = crudo.trim().toLowerCase();
  final sinTildes = StringBuffer();
  for (final letra in minusculas.split('')) {
    sinTildes.write(_sinTilde[letra] ?? letra);
  }
  return sinTildes
      .toString()
      .replaceAll(RegExp('[^a-z0-9 ]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

/// Lo que en Kotlin hace java.text.Normalizer. Dart no trae normalización
/// Unicode en su biblioteca básica, así que se listan las letras acentuadas
/// que aparecen en español.
const _sinTilde = <String, String>{
  'á': 'a',
  'à': 'a',
  'ä': 'a',
  'â': 'a',
  'é': 'e',
  'è': 'e',
  'ë': 'e',
  'ê': 'e',
  'í': 'i',
  'ì': 'i',
  'ï': 'i',
  'î': 'i',
  'ó': 'o',
  'ò': 'o',
  'ö': 'o',
  'ô': 'o',
  'ú': 'u',
  'ù': 'u',
  'ü': 'u',
  'û': 'u',
  'ñ': 'n',
  'ç': 'c',
};
