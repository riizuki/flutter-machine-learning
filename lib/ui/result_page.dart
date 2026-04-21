import 'dart:io';
import 'package:flutter/material.dart';
import 'package:submission/controller/classifier.dart';
import 'package:submission/controller/meal_service.dart';
import 'package:submission/widget/classification_item.dart';

class ResultPage extends StatelessWidget {
  final File image;
  const ResultPage({super.key, required this.image});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        title: const Text('Analysis Result'),
      ),
      body: SafeArea(child: _ResultBody(image: image)),
    );
  }
}

class _ResultBody extends StatefulWidget {
  final File image;
  const _ResultBody({required this.image});

  @override
  State<_ResultBody> createState() => _ResultBodyState();
}

class _ResultBodyState extends State<_ResultBody> {
  late Classifier _classifier;
  late MealService _mealService;

  bool _isLoading = true;
  String? _label;
  double? _score;
  Map<String, dynamic>? _mealData;
  Map<String, dynamic>? _nutritionData;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _classifier = Classifier();
    _mealService = MealService();
    _initAndProcess();
  }

  Future<void> _initAndProcess() async {
    try {
      await _classifier.loadModel();
      await _processImage();
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _processImage() async {
    try {
      final result = await _classifier.predict(widget.image);
      
      if (!mounted) return;
      
      setState(() {
        _label = result['label'];
        _score = result['score'];
      });

      if (_label != null) {
        // Search for recipes on MealDB
        final meal = await _mealService.searchMeal(_label!);
        
        const geminiApiKey = String.fromEnvironment('GEMINI_API_KEY', defaultValue: '');
        Map<String, dynamic>? nutrition;
        if (geminiApiKey.isNotEmpty) {
          try {
            nutrition = await _mealService.getNutritionInfo(_label!, geminiApiKey);
          } catch (_) {
            // Silently fail for optional nutrition info
          }
        }

        if (mounted) {
          setState(() {
            _mealData = meal;
            _nutritionData = nutrition;
            _isLoading = false;
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, color: Colors.red, size: 60),
              const SizedBox(height: 16),
              Text("Error: $_errorMessage", textAlign: TextAlign.center),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () {
                  setState(() {
                    _isLoading = true;
                    _errorMessage = null;
                  });
                  _initAndProcess();
                },
                child: const Text("Retry"),
              )
            ],
          ),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.file(
              widget.image,
              height: 250,
              fit: BoxFit.cover,
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                children: [
                  Text(
                    "Prediction",
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const Divider(),
                  ClassificatioinItem(
                    item: _label ?? "Unknown",
                    value: "${((_score ?? 0) * 100).toStringAsFixed(2)}%",
                  ),
                ],
              ),
            ),
          ),
          if (_nutritionData != null) ...[
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("Nutrition Facts (from Gemini)", style: Theme.of(context).textTheme.titleLarge),
                    const Divider(),
                    _buildNutritionRow("Calories", _nutritionData!['kalori'] ?? "N/A"),
                    _buildNutritionRow("Carbs", _nutritionData!['karbohidrat'] ?? "N/A"),
                    _buildNutritionRow("Fat", _nutritionData!['lemak'] ?? "N/A"),
                    _buildNutritionRow("Fiber", _nutritionData!['serat'] ?? "N/A"),
                    _buildNutritionRow("Protein", _nutritionData!['protein'] ?? "N/A"),
                  ],
                ),
              ),
            ),
          ],
          if (_mealData != null) ...[
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("Recipe Reference (MealDB)", style: Theme.of(context).textTheme.titleLarge),
                    const Divider(),
                    Text(_mealData!['strMeal'], style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    if (_mealData!['strMealThumb'] != null)
                      Image.network(_mealData!['strMealThumb']),
                    const SizedBox(height: 8),
                    const Text("Ingredients:", style: TextStyle(fontWeight: FontWeight.bold)),
                    ..._buildIngredients(_mealData!),
                    const SizedBox(height: 8),
                    const Text("Instructions:", style: TextStyle(fontWeight: FontWeight.bold)),
                    Text(_mealData!['strInstructions'] ?? ""),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildNutritionRow(String label, dynamic value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label),
          Text(value.toString(), style: const TextStyle(fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  List<Widget> _buildIngredients(Map<String, dynamic> meal) {
    List<Widget> list = [];
    for (int i = 1; i <= 20; i++) {
      final ingredient = meal['strIngredient$i'];
      final measure = meal['strMeasure$i'];
      if (ingredient != null && ingredient.toString().trim().isNotEmpty) {
        list.add(Text("- $ingredient ($measure)"));
      }
    }
    return list;
  }
}
