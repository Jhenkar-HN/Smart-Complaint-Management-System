"""
NLP Module for complaint text analysis
- Category classification using TF-IDF + Logistic Regression
- Priority detection using a TF-IDF + Logistic Regression model, with safety rules that can only
  raise the result to high (keyword rules alone are the fallback if the model file is missing)
- Room and asset name fuzzy matching
"""

import pickle
import os
import logging
import re
from typing import Optional, Tuple
from rapidfuzz import fuzz
import numpy as np

logger = logging.getLogger(__name__)

# Global model storage
_classifier = None
_vectorizer = None
_priority_model = None


DEFAULT_MODEL_PATH = os.path.abspath(os.path.join(os.path.dirname(__file__), "models"))


def _load_priority_model(model_path: str):
    global _priority_model
    path = os.path.join(model_path, "priority_classifier.pkl")
    if _priority_model is None and os.path.exists(path):
        try:
            with open(path, 'rb') as f:
                _priority_model = pickle.load(f)["model"]
        except Exception as e:
            logger.error(f"Error loading priority model: {e}")


def load_model(model_path: str = None):
    """Load trained NLP model"""
    global _classifier, _vectorizer

    if _classifier is not None and _vectorizer is not None and _priority_model is not None:
        return

    if model_path is None:
        candidates = [
            DEFAULT_MODEL_PATH,
            os.path.join("nlp", "models"),
            os.path.join("backend", "nlp", "models")
        ]
        model_path = DEFAULT_MODEL_PATH
        for candidate in candidates:
            if os.path.exists(os.path.join(candidate, "classifier.pkl")):
                model_path = candidate
                break

    _load_priority_model(model_path)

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


def model_status() -> dict:
    """Which models are available (used by GET /nlp/health)"""
    load_model()
    return {
        "category_model": _classifier is not None and _vectorizer is not None,
        "priority_model": _priority_model is not None,
    }


def predict_category(text: str) -> Tuple[str, float]:
    """
    Predict complaint category

    Returns:
        Tuple of (category_name, confidence)
    """
    if _classifier is None or _vectorizer is None:
        return "electrical", 0.0  # No model: confidence 0 says this is not a real prediction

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
        return "electrical", 0.0


# Phrases that always mean high priority, whatever the model says. These can only raise a
# prediction: a complaint describing one of these hazards must not be ranked low by a model
# trained on a few hundred sentences. Word boundaries stop "fire" matching "firewall".
_SAFETY_PATTERNS = [re.compile(p) for p in (
    r"\bfire\b", r"\bsmok(e|es|ing)\b", r"\bspark(s|ed|ing)?\b", r"\bshort circuit\b",
    r"\belectric(al)? shocks?\b", r"\b(gives?|giving|got) (a |an )?([a-z]+ )?(shock|shocks|jolt)\b",
    r"\b(burning|burnt) (smell|odou?r)\b", r"\bgas (leak|smell)\b", r"\bsmells? of (gas|lpg)\b",
    r"\bexposed (live )?(wire|wires|wiring|cable|cables)\b", r"\blive wires?\b",
    r"\btrapped\b", r"\b(lift|elevator)\b.*\b(stuck|stopped|trapped)\b",
    r"\b(stuck|trapped)\b.*\b(lift|elevator)\b", r"\bpipe burst\b", r"\bflood(ed|ing)\b",
    r"\bsewage\b.*\b(overflow|overflowing|backing up|spreading|flood)", r"\bemergency\b(?! exit)",
)]
# "no sparks", "not a fire": the hazard word is being denied, so the rule does not apply
_NEGATION = re.compile(r"\b(no|not|without|never)\s+(?:\w+\s+)?(?:or\s+)?$")


def has_safety_hazard(text: str) -> bool:
    """True if the text mentions a safety hazard, unless the mention is negated."""
    text_lower = text.lower()
    for pattern in _SAFETY_PATTERNS:
        for match in pattern.finditer(text_lower):
            if not _NEGATION.search(text_lower[:match.start()]):
                return True
    return False


def detect_priority(text: str) -> str:
    """
    Suggest a priority: safety rules first, then the trained model.
    Falls back to keyword rules when the model file is missing.

    Returns:
        Priority: 'high', 'medium', or 'low'
    """
    if has_safety_hazard(text):
        return 'high'

    load_model()
    if _priority_model is not None:
        try:
            return str(_priority_model.predict([text])[0])
        except Exception as e:
            logger.error(f"Error predicting priority: {e}")

    return detect_priority_by_keywords(text)


def detect_priority_by_keywords(text: str) -> str:
    """
    Original keyword-only method, kept as the fallback and as the evaluation baseline.

    Returns:
        Priority: 'high', 'medium', or 'low'
    """
    text_lower = text.lower()

    # High priority keywords (safety, emergency, flooding, fire/smoke/sparks)
    urgent_keywords = [
        'urgent', 'emergency', 'critical', 'immediately', 'asap',
        'stuck', 'trapped', 'fire', 'smoke', 'sparks', 'short circuit',
        'electric shock', 'water leak', 'flooding', 'pipe burst',
        'dangerous', 'hazard'
    ]

    for keyword in urgent_keywords:
        if keyword in text_lower:
            return 'high'

    # Water overflow is high priority; garbage/dustbin overflow is low/medium
    if 'overflow' in text_lower and not any(w in text_lower for w in ['garbage', 'trash', 'dustbin']):
        return 'high'

    # Medium priority keywords (breakdowns, malfunctions, connectivity failures)
    medium_keywords = [
        'broken', 'not working', 'damaged', 'malfunctioning',
        'flickering', 'slow', 'weak', 'intermittent', 'drops',
        'leaking', 'offline', 'failing', 'blank', 'shuts down',
        'overheating', 'clogged', 'not cooling', 'not spinning',
        'cannot connect', 'will not boot', 'not responding',
        'snapped', 'no internet', 'completely off', 'power cut', 'outage'
    ]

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
        Room name if found with high confidence, else None
    """
    import re

    best_match = None
    best_score = 0

    text_lower = text.lower()

    for room_id, room_no, room_name in rooms_list:
        r_no_lower = str(room_no).lower()
        r_name_lower = str(room_name).lower()

        # Priority 1: Exact room name substring in text
        if r_name_lower in text_lower:
            score = 200 + len(r_name_lower)
        # Priority 2: Exact room number as distinct word in text
        elif re.search(r'\b' + re.escape(r_no_lower) + r'\b', text_lower):
            score = 150 + len(r_no_lower)
        else:
            token_score = fuzz.token_set_ratio(r_name_lower, text_lower)
            partial_score = fuzz.partial_ratio(r_no_lower, text_lower)
            score = max(token_score, partial_score)

        if score > best_score:
            best_score = score
            best_match = room_name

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
    asset_keywords = {
        'projector', 'pc', 'desktop', 'fan', 'light', 'switch',
        'point', 'bench', 'desk', 'tap', 'flush', 'ac', 'lift',
        'whiteboard'
    }

    for asset_id, asset_name in assets_list:
        a_name_lower = str(asset_name).lower()

        # Exact asset name in text
        if a_name_lower in text_lower:
            score = 200 + len(a_name_lower)
        else:
            a_words = [w for w in a_name_lower.split() if w in asset_keywords or len(w) > 3 or w.isdigit()]
            core_nouns = [w for w in a_words if not w.isdigit()]

            # Must contain at least one core noun from the asset name
            if core_nouns and not any(noun in text_lower for noun in core_nouns):
                continue

            token_score = fuzz.token_set_ratio(a_name_lower, text_lower)
            partial_score = fuzz.partial_ratio(a_name_lower, text_lower)
            score = (token_score * 0.7) + (partial_score * 0.3)

        if score > best_score:
            best_score = score
            best_match = asset_name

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
