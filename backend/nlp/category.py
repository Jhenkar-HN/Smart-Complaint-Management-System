"""Fit and serve the same location-independent category pipeline."""

import os
import pickle
import re
import tempfile
from pathlib import Path

import pandas as pd
from sklearn.calibration import CalibratedClassifierCV
from sklearn.feature_extraction.text import ENGLISH_STOP_WORDS, TfidfVectorizer
from sklearn.linear_model import LogisticRegression
from sklearn.model_selection import StratifiedKFold, cross_validate, train_test_split
from sklearn.naive_bayes import ComplementNB
from sklearn.pipeline import FeatureUnion, Pipeline
from sklearn.preprocessing import FunctionTransformer
from sklearn.svm import LinearSVC

SUPPLEMENT = Path(__file__).resolve().parents[2] / "data" / "category_supplement.csv"
LOCATION = re.compile(
    r"\b(?:in\s+|at\s+)?(?:class\s*room|staff\s*room|room|(?:pg\s+)?lab(?:oratory)?)"
    r"\s*(?:no\.?\s*|#\s*)?[-:]?\s*[a-z]?\d{1,4}[a-z]?\b"
    r"|\b(?:on\s+)?(?:(?:the\s+)?(?:ground|first|second|third|fourth|\d+(?:st|nd|rd|th)))\s+floor\b"
    r"|\bfloor\s+\d+\b", re.IGNORECASE
)


def clean_category_text(text):
    text = text.lower().replace("’", "'")
    text = re.sub(r"\b(can't|won't|cannot)\b", "not", text)
    text = re.sub(r"n't\b", " not", text)
    return " ".join(LOCATION.sub(" ", text).split())


def clean_descriptions(texts):
    return [clean_category_text(text) for text in texts]


def split_category_data(df):
    # Keep the original 83 examples fixed for comparison with the earlier model.
    train, test = train_test_split(df, test_size=0.2, random_state=42, stratify=df.category)
    train = pd.concat([train, pd.read_csv(SUPPLEMENT)], ignore_index=True)
    keys = train.text.map(clean_category_text)
    keep = ~keys.duplicated() & ~keys.isin(test.text.map(clean_category_text))
    train = train.loc[keep]
    return train.text, test.text, train.category, test.category


def compare_and_fit(df):
    texts, test_texts, labels, test_labels = split_category_data(df)
    stop_words = sorted(ENGLISH_STOP_WORDS - {"no", "not", "never", "nor", "without"})
    features = FeatureUnion([
        ("words", TfidfVectorizer(ngram_range=(1, 2), stop_words=stop_words)),
        ("characters", TfidfVectorizer(analyzer="char_wb", ngram_range=(3, 5))),
    ])
    candidates = {
        "Logistic regression": LogisticRegression(C=5, max_iter=1000, class_weight="balanced"),
        "Complement NB": ComplementNB(alpha=0.1),
        "Calibrated linear SVM": CalibratedClassifierCV(
            LinearSVC(class_weight="balanced", random_state=42), cv=3
        ),
    }
    folds = StratifiedKFold(n_splits=5, shuffle=True, random_state=42)
    scores = {}
    pipeline = Pipeline([
        ("clean", FunctionTransformer(clean_descriptions)),
        ("features", features),
        ("classifier", None),
    ])
    for name, estimator in candidates.items():
        pipeline.set_params(classifier=estimator)
        results = cross_validate(
            pipeline, texts, labels, cv=folds, scoring=["accuracy", "f1_macro"], error_score="raise"
        )
        scores[name] = results["test_f1_macro"].mean()
        print(f"{name}: accuracy {results['test_accuracy'].mean():.2%}, macro F1 {scores[name]:.2%}")
    winner = max(scores, key=scores.get)
    print(f"Selected by five-fold macro F1: {winner} ({len(texts)} training rows)")
    pipeline.set_params(classifier=candidates[winner])
    return pipeline.fit(texts, labels), test_texts, test_labels


def save_category(model, directory):
    # Publish features and weights together so an interrupted retrain cannot mix versions.
    directory = Path(directory)
    directory.mkdir(parents=True, exist_ok=True)
    output = tempfile.NamedTemporaryFile(dir=directory, delete=False)
    temporary = Path(output.name)
    try:
        with output as stream:
            pickle.dump(model, stream)
        os.replace(temporary, directory / "category.pkl")
    finally:
        temporary.unlink(missing_ok=True)


def load_category(directory):
    directory = Path(directory)
    bundle = directory / "category.pkl"
    if bundle.exists():
        with bundle.open("rb") as stream:
            return pickle.load(stream)
    # Existing installations can still load the original two-file model.
    with (directory / "vectorizer.pkl").open("rb") as features:
        vectorizer = pickle.load(features)
    with (directory / "classifier.pkl").open("rb") as weights:
        classifier = pickle.load(weights)
    return Pipeline([("features", vectorizer), ("classifier", classifier)])
