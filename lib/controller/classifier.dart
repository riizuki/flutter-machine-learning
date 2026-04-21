import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

class Classifier {
  static const String modelFile = "assets/food_classification_v1.tflite";
  static const String labelFile = "assets/food_label.txt";

  late Interpreter _interpreter;
  late List<String> _labels;

  Future<void> loadModel() async {
    _interpreter = await Interpreter.fromAsset(modelFile);
    _labels = await _loadLabels();
  }

  Future<List<String>> _loadLabels() async {
    final labelsRaw = await rootBundle.loadString(labelFile);
    return labelsRaw.split('\n').where((s) => s.isNotEmpty).toList();
  }
  
  Future<Map<String, dynamic>> predict(File imageFile) async {
    final receivePort = ReceivePort();
    await Isolate.spawn(
      _inferenceIsolate,
      _IsolateData(
        imageFile: imageFile,
        interpreterAddress: _interpreter.address,
        labels: _labels,
        responsePort: receivePort.sendPort,
      ),
    );

    return await receivePort.first as Map<String, dynamic>;
  }

  static void _inferenceIsolate(_IsolateData data) async {
    final interpreter = Interpreter.fromAddress(data.interpreterAddress);
    final labels = data.labels;

    final image = img.decodeImage(data.imageFile.readAsBytesSync())!;
    final resizedImage = img.copyResize(image, width: 224, height: 224);

    final input = _imageToByteListUint8(resizedImage, 224).reshape([1, 224, 224, 3]);
    
    // Gunakan list int untuk output karena model quantized mengeluarkan nilai int (0-255)
    final output = List.filled(1 * labels.length, 0).reshape([1, labels.length]);

    interpreter.run(input, output);

    // Ambil hasil dan konversi ke double (skor 0.0 - 1.0)
    final List<int> resultsInt = List<int>.from(output[0]);
    final List<double> results = resultsInt.map((v) => v / 255.0).toList();
    
    double maxScore = -1.0;
    int maxIndex = -1;

    for (int i = 0; i < results.length; i++) {
      if (results[i] > maxScore) {
        maxScore = results[i];
        maxIndex = i;
      }
    }

    data.responsePort.send({
      "label": labels[maxIndex],
      "score": maxScore,
    });
  }

  static Uint8List _imageToByteListUint8(img.Image image, int inputSize) {
    var convertedBytes = Uint8List(1 * inputSize * inputSize * 3);
    int pixelIndex = 0;
    for (var i = 0; i < inputSize; i++) {
      for (var j = 0; j < inputSize; j++) {
        var pixel = image.getPixel(j, i);
        // Masukkan nilai 0-255 langsung tanpa dibagi 255.0
        convertedBytes[pixelIndex++] = pixel.r.toInt();
        convertedBytes[pixelIndex++] = pixel.g.toInt();
        convertedBytes[pixelIndex++] = pixel.b.toInt();
      }
    }
    return convertedBytes;
  }
}

class _IsolateData {
  final File imageFile;
  final int interpreterAddress;
  final List<String> labels;
  final SendPort responsePort;

  _IsolateData({
    required this.imageFile,
    required this.interpreterAddress,
    required this.labels,
    required this.responsePort,
  });
}
