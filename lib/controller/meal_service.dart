import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:google_generative_ai/google_generative_ai.dart';

class MealService {
  static const String _mealDbBaseUrl = "https://www.themealdb.com/api/json/v1/1";

  Future<Map<String, dynamic>?> searchMeal(String name) async {
    final response = await http.get(Uri.parse("$_mealDbBaseUrl/search.php?s=$name"));
    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      if (data['meals'] != null && data['meals'].isNotEmpty) {
        return data['meals'][0];
      }
    }
    return null;
  }

  Future<Map<String, dynamic>> getNutritionInfo(String foodName, String apiKey) async {
    final model = GenerativeModel(
      model: 'gemini-1.5-flash-latest',
      apiKey: apiKey,
      systemInstruction: Content.system("Saya adalah suatu mesin yang mampu mengidentifikasi nutrisi atau kandungan gizi pada makanan layaknya uji laboratorium makanan. Hal yang bisa diidentifikasi adalah kalori, karbohidrat, lemak, serat, dan protein pada makanan. Satuan dari indikator tersebut berupa gram. Berikan output dalam format JSON."),
    );

    final prompt = "Nama makanannya adalah $foodName.";
    final content = [Content.text(prompt)];
    final response = await model.generateContent(content);
    
    try {
      final text = response.text!;
      final jsonString = text.substring(text.indexOf('{'), text.lastIndexOf('}') + 1);
      return json.decode(jsonString);
    } catch (e) {
      return {
        "kalori": "Unknown",
        "karbohidrat": "Unknown",
        "lemak": "Unknown",
        "serat": "Unknown",
        "protein": "Unknown",
      };
    }
  }
}
