"""
NLP Module for complaint text analysis
- Category classification using TF-IDF + Logistic Regression
- Priority detection using keyword rules
- Room and asset name fuzzy matching
"""

import pickle
import os
import logging
from typing import Optional, Tuple
from rapidfuzz import fuzz
import numpy as np

logger = logging.getLogger(__name__)

# Global model storage
_classifier = None
_vectorizer = None


def load_model(model_path: str = "nlp/models"):
    """Load trained NLP model"""
    global _classifier, _vectorizer

    if _classifier is not None and _vectorizer is not None:
        return

    try:
        vectorizer_path = os.path.join(model_path, "vectorizer.pkl")
        classifier_path = os.path.join(model_path, "classifier.pkl")

        if not os.path.exists(vectorizer_path) or not os.path.exists(classifier_path):
            logger.warning("NLP models not found. Train models first with train.py")
            return

        with open(vectorizer_path, 'rb') as f:
            _vectorizer = pickle.load(f)

        with open(classifier_path, 'rb') as f:
            _classifier = pickle.load(f)

        logger.info("NLP models loaded successfully")

    except Exception as e:
        logger.error(f"Error loading NLP models: {e}")


def predict_category(text: str) -> Tuple[str, float]:
    """
    Predict complaint category

    Returns:
        Tuple of (category_name, confidence)
    """
    if _classifier is None or _vectorizer is None:
        return "electrical", 0.5  # Default fallback

    try:
        # Vectorize text
        X = _vectorizer.transform([text.lower()])

        # Predict
        prediction = _classifier.predict(X)[0]
        probabilities = _classifier.predict_proba(X)[0]
        confidence = float(np.max(probabilities))

        return prediction, confidence

    except Exception as e:
        logger.error(f"Error predicting category: {e}")
        return "electrical", 0.5


def detect_priority(text: str) -> str:
    """
    Detect priority based on urgent keywords

    Returns:
        Priority: 'high', 'medium', or 'low'
    """
    text_lower = text.lower()

    # High priority keywords
    urgent_keywords = [
        'urgent', 'emergency', 'critical', 'immediately', 'asap',
        'stuck', 'trapped', 'fire', 'smoke', 'sparks', 'short circuit',
        'electric shock', 'water leak', 'flooding', 'overflow',
        'no power', 'complete failure', 'dangerous', 'hazard'
    ]

    # Medium priority keywords
    medium_keywords = [
        'broken', 'not working', 'damaged', 'malfunctioning',
        'flickering', 'slow', 'weak', 'intermittent'
    ]

    # Check for urgent keywords
    for keyword in urgent_keywords:
        if keyword in text_lower:
            return 'high'

    # Check for medium keywords
    for keyword in medium_keywords:
        if keyword in text_lower:
            return 'medium'

    return 'low'


def fuzzy_match_room(text: str, rooms_list: list) -> Optional[str]:
    """
    Fuzzy match room number/name from text

    Args:
        text: Complaint text
        rooms_list: List of (room_id, room_no, room_name) tuples

    Returns:
        Room name if found with confidence > 80%, else None
    """
    best_match = None
    best_score = 0

    text_lower = text.lower()

    for room_id, room_no, room_name in rooms_list:
        # Check room number
        room_no_score = fuzz.partial_ratio(room_no.lower(), text_lower)
        if room_no_score > best_score:
            best_score = room_no_score
            best_match = room_name

        # Check room name
        room_name_score = fuzz.partial_ratio(room_name.lower(), text_lower)
        if room_name_score > best_score:
            best_score = room_name_score
            best_match = room_name

    # Return only if confidence is high enough
    if best_score >= 80:
        return best_match

    return None


def fuzzy_match_asset(text: str, assets_list: list) -> Optional[str]:
    """
    Fuzzy match asset name from text

    Args:
        text: Complaint text
        assets_list: List of (asset_id, asset_name) tuples

    Returns:
        Asset name if found with confidence > 75%, else None
    """
    best_match = None
    best_score = 0

    text_lower = text.lower()

    for asset_id, asset_name in assets_list:
        score = fuzz.partial_ratio(asset_name.lower(), text_lower)
        if score > best_score:
            best_score = score
            best_match = asset_name

    # Return only if confidence is high enough
    if best_score >= 75:
        return best_match

    return None


def suggest_complaint_details(text: str, rooms_list: list = None, assets_list: list = None) -> dict:
    """
    Analyze complaint text and suggest category, priority, room, and asset

    Args:
        text: Complaint description
        rooms_list: List of (room_id, room_no, room_name) tuples from DB
        assets_list: List of (asset_id, asset_name) tuples from DB

    Returns:
        Dictionary with suggestions
    """
    # Load model if not already loaded
    load_model()

    # Predict category
    category, confidence = predict_category(text)

    # Detect priority
    priority = detect_priority(text)

    # Fuzzy match room
    detected_room = None
    if rooms_list:
        detected_room = fuzzy_match_room(text, rooms_list)

    # Fuzzy match asset
    detected_asset = None
    if assets_list:
        detected_asset = fuzzy_match_asset(text, assets_list)

    return {
        "predicted_category": category,
        "confidence": confidence,
        "suggested_priority": priority,
        "detected_room": detected_room,
        "detected_asset": detected_asset
    }
