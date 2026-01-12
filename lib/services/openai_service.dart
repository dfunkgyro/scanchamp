import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';

class OpenAIService {
  static final OpenAIService _instance = OpenAIService._internal();
  factory OpenAIService() => _instance;
  OpenAIService._internal();

  final String _baseUrl = 'https://api.openai.com/v1';
  String? _apiKey;
  bool _isInitialized = false;

  bool get isInitialized => _isInitialized;

  Future<void> initialize() async {
    _apiKey = dotenv.get('OPENAI_API_KEY');
    _isInitialized = _apiKey != null && _apiKey!.isNotEmpty;
  }

  Future<String?> generateProductDescription(
    String productName,
    String code,
  ) async {
    if (!_isInitialized) return null;

    try {
      final response = await http.post(
        Uri.parse('$_baseUrl/chat/completions'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $_apiKey',
        },
        body: jsonEncode({
          'model': 'gpt-3.5-turbo',
          'messages': [
            {
              'role': 'system',
              'content':
                  'You are a helpful inventory management assistant. Generate concise, professional product descriptions.',
            },
            {
              'role': 'user',
              'content':
                  'Generate a brief product description for "$productName" (Code: $code). Keep it under 100 characters.',
            },
          ],
          'max_tokens': 100,
          'temperature': 0.7,
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['choices'][0]['message']['content'].trim();
      }
    } catch (e) {
      print('OpenAI API error: $e');
    }
    return null;
  }

  Future<Map<String, String>?> suggestProductInfoFromCode(String code) async {
    if (!_isInitialized) return null;

    try {
      final response = await http.post(
        Uri.parse('$_baseUrl/chat/completions'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $_apiKey',
        },
        body: jsonEncode({
          'model': 'gpt-4o-mini',
          'messages': [
            {
              'role': 'system',
              'content':
                  'You help identify inventory items. Respond ONLY with JSON.'
            },
            {
              'role': 'user',
              'content':
                  'Given the code "$code", guess a likely product name, category, and short description. Return JSON with keys: product_name, category, description.'
            },
          ],
          'max_tokens': 120,
          'temperature': 0.4,
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final content = data['choices'][0]['message']['content'].trim();
        final parsed = jsonDecode(content) as Map<String, dynamic>;
        return {
          'product_name': parsed['product_name']?.toString() ?? 'Product $code',
          'category': parsed['category']?.toString() ?? 'Other',
          'description': parsed['description']?.toString() ?? '',
        };
      }
    } catch (e) {
      print('OpenAI suggestion error: $e');
    }
    return null;
  }

  Future<Map<String, String>?> extractProductInfoFromImage(
    Uint8List imageBytes,
  ) async {
    if (!_isInitialized) return null;

    try {
      final encoded = base64Encode(imageBytes);
      final response = await http.post(
        Uri.parse('$_baseUrl/chat/completions'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $_apiKey',
        },
        body: jsonEncode({
          'model': 'gpt-4o-mini',
          'messages': [
            {
              'role': 'system',
              'content':
                  'Extract product info from the image. Respond ONLY with JSON.',
            },
            {
              'role': 'user',
              'content': [
                {
                  'type': 'text',
                  'text':
                      'Identify product name, category, and short description from this item image. Return JSON with keys: product_name, category, description.'
                },
                {
                  'type': 'image_url',
                  'image_url': {
                    'url': 'data:image/jpeg;base64,$encoded'
                  }
                }
              ]
            },
          ],
          'max_tokens': 200,
          'temperature': 0.2,
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final content = data['choices'][0]['message']['content'].trim();
        final parsed = jsonDecode(content) as Map<String, dynamic>;
        return {
          'product_name': parsed['product_name']?.toString() ?? '',
          'category': parsed['category']?.toString() ?? '',
          'description': parsed['description']?.toString() ?? '',
        };
      }
    } catch (e) {
      print('OpenAI OCR error: $e');
    }
    return null;
  }

  Future<String?> categorizeProduct(String productName) async {
    if (!_isInitialized) return null;

    try {
      final response = await http.post(
        Uri.parse('$_baseUrl/chat/completions'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $_apiKey',
        },
        body: jsonEncode({
          'model': 'gpt-3.5-turbo',
          'messages': [
            {
              'role': 'system',
              'content':
                  'Categorize products into one of these categories: Electronics, Clothing, Food, Books, Home & Garden, Health & Beauty, Sports, Toys, Automotive, Office Supplies, Other. Respond with only the category name.',
            },
            {'role': 'user', 'content': 'Categorize: $productName'},
          ],
          'max_tokens': 20,
          'temperature': 0.3,
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['choices'][0]['message']['content'].trim();
      }
    } catch (e) {
      print('OpenAI categorization error: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>?> analyzeInventoryTrends(
    List<Map<String, dynamic>> inventoryData,
  ) async {
    if (!_isInitialized) return null;

    try {
      final response = await http.post(
        Uri.parse('$_baseUrl/chat/completions'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $_apiKey',
        },
        body: jsonEncode({
          'model': 'gpt-3.5-turbo',
          'messages': [
            {
              'role': 'system',
              'content':
                  'Analyze inventory data and provide insights about stock levels, potential shortages, and recommendations.',
            },
            {
              'role': 'user',
              'content':
                  'Analyze this inventory data: ${jsonEncode(inventoryData)}',
            },
          ],
          'max_tokens': 500,
          'temperature': 0.5,
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return {'analysis': data['choices'][0]['message']['content'].trim()};
      }
    } catch (e) {
      print('OpenAI analysis error: $e');
    }
    return null;
  }

  Future<String?> refineInventorySearch(
    String query,
    List<Map<String, dynamic>> inventoryData,
  ) async {
    if (!_isInitialized) return null;

    try {
      final preview = inventoryData.take(30).map((item) {
        return {
          'code': item['code'],
          'name': item['product_name'],
          'category': item['category'],
        };
      }).toList();

      final response = await http.post(
        Uri.parse('$_baseUrl/chat/completions'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $_apiKey',
        },
        body: jsonEncode({
          'model': 'gpt-4o-mini',
          'messages': [
            {
              'role': 'system',
              'content':
                  'You help map a natural language query to inventory keywords.',
            },
            {
              'role': 'user',
              'content':
                  'Given this inventory preview: ${jsonEncode(preview)} and the search query "$query", return a short keyword query string.',
            },
          ],
          'max_tokens': 50,
          'temperature': 0.2,
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['choices'][0]['message']['content'].trim();
      }
    } catch (e) {
      print('OpenAI search error: $e');
    }
    return null;
  }
}
