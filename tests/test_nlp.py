"""
NLP Unit & Integration Tests
Tests model loading, TF-IDF classification, priority detection, and fuzzy matching
"""

import os
import sys
import pytest

# Ensure backend is in path
sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "backend")))

from nlp import predict
from nlp.predict import (
    load_model,
    predict_category,
    detect_priority,
    has_safety_hazard,
    fuzzy_match_room,
    fuzzy_match_asset,
    suggest_complaint_details
)


@pytest.fixture(scope="module", autouse=True)
def setup_nlp_models():
    """Ensure NLP models are loaded"""
    load_model()


def test_model_files_exist():
    assert predict.model_status()["category_model"]


def test_projector_category_ignores_location():
    plain = predict_category("The projector is not working.")
    assert plain[0] == "equipment"
    for location in ("Classroom 201", "Lab 12", "Room L102", "Staff Room 3"):
        assert predict_category(f"The projector in {location} is not working.") == plain
    assert predict_category("Power socket sparks when I plug in the projector")[0] == "electrical"


def test_category_features_preserve_negation():
    from nlp.category import clean_category_text

    assert clean_category_text("Fan in Classroom 101 isn't working") == "fan is not working"
    words = dict(predict._classifier["features"].transformer_list)["words"]
    assert "not working" in words.build_analyzer()("not working")


def test_predict_category_electrical():
    """Test category prediction for electrical issues"""
    category, confidence = predict_category("Ceiling fan not working and LED light flickering")
    assert category == "electrical"
    assert 0.0 <= confidence <= 1.0


def test_predict_category_network():
    """Test category prediction for network issues"""
    category, confidence = predict_category("Ethernet port has no internet and wifi is down")
    assert category == "network"
    assert 0.0 <= confidence <= 1.0


def test_predict_category_plumbing():
    """Test category prediction for plumbing issues"""
    category, confidence = predict_category("Washroom tap is leaking water continuously")
    assert category == "plumbing"
    assert 0.0 <= confidence <= 1.0


def test_detect_priority_levels():
    """Test rule-based priority detection"""
    # High priority keywords
    assert detect_priority("Urgent! Electrical socket sparking with smoke") == "high"
    assert detect_priority("Water pipe burst, emergency flooding") == "high"
    assert detect_priority("Elevator stuck with people trapped") == "high"

    # Medium priority keywords
    assert detect_priority("Desktop monitor is malfunctioning and slow") == "medium"
    assert detect_priority("Chair leg is broken and damaged") == "medium"

    # Low priority default
    assert detect_priority("Dust on table in room 101") == "low"


@pytest.mark.parametrize("text", [
    "Sparks are coming out of the socket",
    "Smoke rising from the panel",
    "Students trapped in the elevator",
    "The lift has stopped between floors",
    "Corridor is flooded near the stairs",
    "Bare live wire hanging from the ceiling",
    "It gives a mild shock when touched",
    "Fan is not working and sparks came out",  # "not" here does not deny the sparks
])
def test_safety_words_always_force_high(text):
    assert has_safety_hazard(text)
    assert detect_priority(text) == "high"


@pytest.mark.parametrize("text", [
    "Firewall settings need updating",        # "fire" must match as a whole word
    "Desk drawer is stuck",                   # stuck only matters for a lift
    "No sparks or smoke, the socket is just loose",  # the hazard is denied
    "Emergency exit sign needs dusting",
    "Fan is not smoking but rattles a bit",
])
def test_safety_rule_avoids_false_alarms(text):
    assert not has_safety_hazard(text)


def test_priority_works_without_model_file(monkeypatch):
    """Keyword rules take over if the priority model is missing"""
    monkeypatch.setattr(predict, "_priority_model", None)
    monkeypatch.setattr(predict, "_load_priority_model", lambda path: None)
    assert detect_priority("Chair leg is broken and damaged") == "medium"
    assert detect_priority("Dust on table in room 101") == "low"
    assert detect_priority("Sparks from the socket") == "high"


def test_priority_model_is_loaded_and_recognises_implicit_urgency():
    """Sentences not in the training file, with no safety keyword, so the model decides"""
    assert predict.model_status()["priority_model"] is True
    assert detect_priority("Water pooling right under the main electrical board") == "high"
    assert detect_priority("Please dust the notice board when convenient") == "low"


def test_fuzzy_match_room():
    """Test fuzzy matching of campus room numbers and names"""
    rooms = [
        (1, "L001", "DBMS Lab"),
        (2, "L002", "OS Lab"),
        (3, "101", "Classroom 101")
    ]
    # Match by room number
    assert fuzzy_match_room("Complaint in room l001 please fix", rooms) == "DBMS Lab"
    # Match by lab name
    assert fuzzy_match_room("In the OS Lab projector has issues", rooms) == "OS Lab"
    # No match
    assert fuzzy_match_room("General campus complaint", rooms) is None


def test_fuzzy_match_asset():
    """Test fuzzy matching of asset names"""
    assets = [
        (1, "Epson Projector 1"),
        (2, "Dell Desktop PC 14"),
        (3, "Havells Ceiling Fan 2")
    ]
    assert fuzzy_match_asset("The epson projector is not displaying anything", assets) == "Epson Projector 1"
    assert fuzzy_match_asset("Dell desktop pc keyboard problem", assets) == "Dell Desktop PC 14"
    assert fuzzy_match_asset("Something unrelated", assets) is None


def test_suggest_complaint_details():
    """Test end-to-end NLP suggest pipeline"""
    rooms = [(1, "L001", "DBMS Lab")]
    assets = [(1, "Epson Projector 1")]

    suggestion = suggest_complaint_details(
        "Critical emergency! Epson projector in DBMS Lab is smoking urgently",
        rooms_list=rooms,
        assets_list=assets
    )

    assert suggestion["suggested_priority"] == "high"
    assert suggestion["detected_room"] == "DBMS Lab"
    assert suggestion["detected_asset"] == "Epson Projector 1"
    assert suggestion["predicted_category"] in ["electrical", "equipment"]
    assert suggestion["confidence"] > 0
