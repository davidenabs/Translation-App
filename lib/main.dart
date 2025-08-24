import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:translator/translator.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';

Future<void> requestMicrophonePermission() async {
  var status = await Permission.microphone.status;
  if (!status.isGranted) {
    await Permission.microphone.request();
  }
}

void main() {
  runApp(const MyApp());
}

class TranslationHistory {
  final String inputText;
  final String outputText;
  final String fromLanguage;
  final String toLanguage;
  final DateTime timestamp;

  TranslationHistory({
    required this.inputText,
    required this.outputText,
    required this.fromLanguage,
    required this.toLanguage,
    required this.timestamp,
  });

  // Convert to JSON for storage
  Map<String, dynamic> toJson() {
    return {
      'inputText': inputText,
      'outputText': outputText,
      'fromLanguage': fromLanguage,
      'toLanguage': toLanguage,
      'timestamp': timestamp.millisecondsSinceEpoch,
    };
  }

  // Create from JSON
  factory TranslationHistory.fromJson(Map<String, dynamic> json) {
    return TranslationHistory(
      inputText: json['inputText'] ?? '',
      outputText: json['outputText'] ?? '',
      fromLanguage: json['fromLanguage'] ?? '',
      toLanguage: json['toLanguage'] ?? '',
      timestamp: DateTime.fromMillisecondsSinceEpoch(json['timestamp'] ?? 0),
    );
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        textTheme: GoogleFonts.poppinsTextTheme(),
        scaffoldBackgroundColor: const Color(0xFFF4F6F8),
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            padding: const EdgeInsets.symmetric(vertical: 16),
            textStyle: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      ),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late TextEditingController inputController;
  late TextEditingController outputController;
  final translator = GoogleTranslator();
  final FlutterTts flutterTts = FlutterTts();
  late stt.SpeechToText speech;

  String inputLanguage = 'en';
  String outputLanguage = 'ha';
  bool isListening = false;
  bool isTranslating = false;
  bool isSpeaking = false;
  List<TranslationHistory> translationHistory = [];

  // Language options with their display names and codes
  final Map<String, String> languages = {
    'English': 'en',
    'Hausa': 'ha',
    'Igbo': 'ig',
  };

  @override
  void initState() {
    super.initState();
    initializeAsyncStuff();
    inputController = TextEditingController();
    outputController = TextEditingController(text: "Result here...");
    speech = stt.SpeechToText();
    flutterTts.setPitch(1.0);
    flutterTts.setSpeechRate(0.5);
    _loadHistory(); // Load history from SharedPreferences
  }

  @override
  void dispose() {
    inputController.dispose();
    outputController.dispose();
    speech.stop();
    super.dispose();
  }

   Future<void> initializeAsyncStuff() async {
    await requestMicrophonePermission();
  }

  // Load translation history from SharedPreferences
  Future<void> _loadHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final historyJson = prefs.getStringList('translation_history') ?? [];
      
      setState(() {
        translationHistory = historyJson
            .map((jsonString) {
              try {
                final Map<String, dynamic> json = jsonDecode(jsonString);
                return TranslationHistory.fromJson(json);
              } catch (e) {
                print('Error parsing history item: $e');
                return null;
              }
            })
            .where((item) => item != null)
            .cast<TranslationHistory>()
            .toList();
      });
    } catch (e) {
      print('Error loading history: $e');
    }
  }

  // Save translation history to SharedPreferences
  Future<void> _saveHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final historyJson = translationHistory
          .map((item) => jsonEncode(item.toJson()))
          .toList();
      await prefs.setStringList('translation_history', historyJson);
    } catch (e) {
      print('Error saving history: $e');
    }
  }

  // Clear all history from SharedPreferences
  Future<void> _clearHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('translation_history');
      setState(() {
        translationHistory.clear();
      });
    } catch (e) {
      print('Error clearing history: $e');
    }
  }

  Future<void> translateText() async {
    final inputText = inputController.text.trim();
    if (inputText.isEmpty) return;
setState(() {
      isTranslating = true;
    });
    try {
      final translated = await translator.translate(
        inputText,
        from: inputLanguage,
        to: outputLanguage,
      );
      
      setState(() {
        outputController.text = translated.text;

      });

      // Add to history
      final historyItem = TranslationHistory(
        inputText: inputText,
        outputText: translated.text,
        fromLanguage: getLanguageName(inputLanguage),
        toLanguage: getLanguageName(outputLanguage),
        timestamp: DateTime.now(),
      );
      
      setState(() {
        translationHistory.insert(0, historyItem); // Add to beginning
        // Keep only last 50 translations
        if (translationHistory.length > 50) {
          translationHistory = translationHistory.take(50).toList();
        }
      });
      
      // Save to SharedPreferences
      await _saveHistory();
    } catch (e) {
      setState(() {
        outputController.text = "Translation error: ${e.toString()}";
      });
    } finally {
       setState(() {
      isTranslating = false;
    });
    }
  }

  String getLanguageName(String code) {
    return languages.entries
        .firstWhere((entry) => entry.value == code)
        .key;
  }

  String hausaToPhonetics(String text) {
    return text
        .replaceAll("gida", "geeda")
        .replaceAll("zamu", "zamu")
        .replaceAll("ka", "kaa")
        .replaceAll("tafi", "tafee")
        .replaceAll("na", "naa")
        .replaceAll("dake", "daakay");
  }

  String igboToPhonetics(String text) {
    return text
        .replaceAll("ndewo", "ndeh-woh")
        .replaceAll("kedu", "keh-doo")
        .replaceAll("nke", "n-keh")
        .replaceAll("aha", "ah-hah")
        .replaceAll("ebe", "eh-beh")
        .replaceAll("onye", "on-yeh");
  }

  Future<void> speakText() async {
    String toSpeak = outputController.text;
    if (toSpeak == "Result here..." || toSpeak.isEmpty) return;

    try {
      if (outputLanguage == 'ha') {
        await flutterTts.setLanguage('en-US');
        toSpeak = hausaToPhonetics(toSpeak);
      } else if (outputLanguage == 'ig') {
        await flutterTts.setLanguage('en-US');
        toSpeak = igboToPhonetics(toSpeak);
      } else {
        await flutterTts.setLanguage('en');
      }
      await flutterTts.speak(toSpeak);
    } catch (e) {
      print('TTS Error: $e');
    }
  }

  Future<void> listenToSpeech() async {
    bool available = await speech.initialize(
      onStatus: (status) => {
        if (status == 'listening')
          {setState(() => isListening = true)}
        else if (status == 'notListening')
          {setState(() => isListening = false)},
      },
      onError: (error) => {
        print("Error: $error"),
        setState(() => isListening = false),
      },
    );

    if (available) {
      setState(() => isListening = true);
      speech.listen(
        onResult: (result) {
          setState(() {
            inputController.text = result.recognizedWords;
          });
        },
      );
    }
    // bool available = await speech.initialize(
    //   onStatus: (status) => print('Speech status: $status'),
    //   onError: (error) => print('Speech error: $error'),
    // );

    // if (available) {
    //   setState(() => isListening = true);
    //   speech.listen(
    //     onResult: (result) {
    //       setState(() {
    //         inputController.text = result.recognizedWords;
    //       });
    //     },
    //   );
    // }
  }

  void stopListening() {
    speech.stop();
    setState(() => isListening = false);
  }

  void showHistoryDialog() {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        child: Container(
          width: double.maxFinite,
          height: MediaQuery.of(context).size.height * 0.7,
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.blue,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(4),
                    topRight: Radius.circular(4),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Translation History',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: translationHistory.isEmpty
                    ? const Center(
                        child: Text('No translation history yet.'),
                      )
                    : ListView.builder(
                        itemCount: translationHistory.length,
                        itemBuilder: (context, index) {
                          final item = translationHistory[index];
                          return Card(
                            margin: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            child: ListTile(
                              title: Text(
                                item.inputText,
                                style: const TextStyle(fontWeight: FontWeight.bold),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.outputText,
                                    style: TextStyle(color: Colors.grey[600]),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${item.fromLanguage} → ${item.toLanguage}',
                                    style: TextStyle(
                                      color: Colors.blue,
                                      fontSize: 12,
                                    ),
                                  ),
                                  Text(
                                    '${item.timestamp.day}/${item.timestamp.month}/${item.timestamp.year} ${item.timestamp.hour}:${item.timestamp.minute.toString().padLeft(2, '0')}',
                                    style: TextStyle(
                                      color: Colors.grey,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                              onTap: () {
                                setState(() {
                                  inputController.text = item.inputText;
                                  outputController.text = item.outputText;
                                  inputLanguage = languages[item.fromLanguage]!;
                                  outputLanguage = languages[item.toLanguage]!;
                                });
                                Navigator.pop(context);
                              },
                            ),
                          );
                        },
                      ),
              ),
              if (translationHistory.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.clear_all),
                    label: const Text('Clear History'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () {
                      showDialog(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: const Text('Clear History'),
                          content: const Text('Are you sure you want to clear all translation history? This action cannot be undone.'),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(context),
                              child: const Text('Cancel'),
                            ),
                            TextButton(
                              onPressed: () async {
                                await _clearHistory();
                                Navigator.pop(context); // Close confirmation dialog
                                Navigator.pop(context); // Close history dialog
                              },
                              child: const Text('Clear', style: TextStyle(color: Colors.red)),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Voice Translator"),
        centerTitle: true,
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: Stack(
              children: [
                const Icon(Icons.history),
                if (translationHistory.isNotEmpty)
                  Positioned(
                    right: 0,
                    top: 0,
                    child: Container(
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        color: Colors.red,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      constraints: const BoxConstraints(
                        minWidth: 16,
                        minHeight: 16,
                      ),
                      child: Text(
                        '${translationHistory.length}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
              ],
            ),
            onPressed: showHistoryDialog,
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 10),
              TextField(
                controller: inputController,
                maxLines: 4,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  hintText: "Type or speak something...",
                  suffixIcon: IconButton(
                    icon: Icon(
                      isListening ? Icons.mic : Icons.mic_none,
                      color: isListening ? Colors.red : Colors.blue,
                    ),
                    onPressed: isListening ? stopListening : listenToSpeech,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  Expanded(
                    child: DropdownButton<String>(
                      value: inputLanguage,
                      isExpanded: true,
                      onChanged: (newValue) => setState(() => inputLanguage = newValue!),
                      items: languages.entries.map((entry) {
                        return DropdownMenuItem(
                          value: entry.value,
                          child: Text(entry.key),
                        );
                      }).toList(),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: Icon(Icons.arrow_forward),
                  ),
                  Expanded(
                    child: DropdownButton<String>(
                      value: outputLanguage,
                      isExpanded: true,
                      onChanged: (newValue) => setState(() => outputLanguage = newValue!),
                      items: languages.entries.map((entry) {
                        return DropdownMenuItem(
                          value: entry.value,
                          child: Text(entry.key),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                icon: const Icon(Icons.translate),
                label: isTranslating
                    ? const Text("Translating...")
                    : const Text("Translate"),
                onPressed: isTranslating
                    ? null
                    : () async {
                        await translateText();
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue,
                  foregroundColor: Colors.white,
                ),
              ),
              const SizedBox(height: 10),
              ElevatedButton.icon(
                icon: const Icon(Icons.volume_up),
                label: isSpeaking
                    ? const Text("Speaking...")
                    : const Text("Speak"),
                onPressed: isSpeaking
                    ? null
                    : () async {
                        setState(() => isSpeaking = true);
                        await speakText();
                        setState(() => isSpeaking = false);
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.blue,
                ),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: outputController,
                maxLines: 5,
                readOnly: true,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(
                  labelText: "Translation Output",
                  border: OutlineInputBorder(),
                ),
              ),
              if (translationHistory.isNotEmpty) ...[
                const SizedBox(height: 20),
                Text(
                  'Recent Translations:',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  height: 120,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: translationHistory.take(5).length,
                    itemBuilder: (context, index) {
                      final item = translationHistory[index];
                      return Container(
                        width: 200,
                        margin: const EdgeInsets.only(right: 8),
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(8.0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.inputText,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  item.outputText,
                                  style: TextStyle(
                                    color: Colors.grey[600],
                                    fontSize: 11,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const Spacer(),
                                Text(
                                  '${item.fromLanguage} → ${item.toLanguage}',
                                  style: const TextStyle(
                                    color: Colors.blue,
                                    fontSize: 10,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}