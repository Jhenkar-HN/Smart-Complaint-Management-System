class NLPSuggestion {
  final String predictedCategory;
  final double confidence;
  final String suggestedPriority;
  final String? detectedRoom;
  final String? detectedAsset;

  NLPSuggestion({
    required this.predictedCategory,
    required this.confidence,
    required this.suggestedPriority,
    this.detectedRoom,
    this.detectedAsset,
  });

  factory NLPSuggestion.fromJson(Map<String, dynamic> json) {
    return NLPSuggestion(
      predictedCategory: json['predicted_category'] as String? ?? 'general',
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0.0,
      suggestedPriority: json['suggested_priority'] as String? ?? 'medium',
      detectedRoom: json['detected_room'] as String?,
      detectedAsset: json['detected_asset'] as String?,
    );
  }
}

