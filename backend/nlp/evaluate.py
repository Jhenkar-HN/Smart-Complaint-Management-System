"""
NLP Model Evaluation Script
Evaluates TF-IDF + Logistic Regression model on held-out split and realistic sample benchmarks.
Reports accuracy, per-class precision/recall, confusion matrix, and sample-level metric breakdowns.
"""

import os
import sys
import pickle
import pandas as pd
import numpy as np
from rapidfuzz import fuzz, process
from sklearn.model_selection import StratifiedKFold, cross_val_score, train_test_split
from sklearn.metrics import accuracy_score, classification_report, confusion_matrix

# Ensure backend directory is in python path
current_dir = os.path.dirname(os.path.abspath(__file__))
backend_dir = os.path.abspath(os.path.join(current_dir, ".."))
project_root = os.path.abspath(os.path.join(backend_dir, ".."))
if backend_dir not in sys.path:
    sys.path.insert(0, backend_dir)
if project_root not in sys.path:
    sys.path.insert(0, project_root)

from nlp.predict import suggest_complaint_details, load_model, has_safety_hazard, detect_priority_by_keywords
from nlp.train_priority import (
    PRIORITY_DATA_PATH, RANDOM_STATE, build_pipeline, choose_hyperparameters, load_data, split_data,
)


def get_data_paths():
    data_path = os.path.join(project_root, "data", "complaints_labelled.csv")
    model_dir = os.path.join(backend_dir, "nlp", "models")
    samples_path = os.path.join(project_root, "tests", "nlp_samples.csv")
    return data_path, model_dir, samples_path


def evaluate_held_out_split(data_path: str, model_dir: str):
    """Evaluate model on held-out 20% test split"""
    print("\n" + "=" * 70)
    print(" 1. HELD-OUT TEST SPLIT EVALUATION (Category Classifier)")
    print("=" * 70)

    if not os.path.exists(data_path):
        print(f"Error: Training data file not found at {data_path}")
        return None

    df = pd.read_csv(data_path)
    print(f"Dataset: {data_path} ({len(df)} total rows across {df['category'].nunique()} classes)")

    X_train, X_test, y_train, y_test = train_test_split(
        df['text'], df['category'],
        test_size=0.2,
        random_state=42,
        stratify=df['category']
    )
    print(f"Split sizes: Train={len(X_train)} ({len(X_train)/len(df)*100:.1f}%), Test={len(X_test)} ({len(X_test)/len(df)*100:.1f}%)")

    vec_path = os.path.join(model_dir, "vectorizer.pkl")
    clf_path = os.path.join(model_dir, "classifier.pkl")

    if not os.path.exists(vec_path) or not os.path.exists(clf_path):
        print(f"Error: Models not found in {model_dir}. Please train first.")
        return None

    with open(vec_path, 'rb') as f:
        vectorizer = pickle.load(f)
    with open(clf_path, 'rb') as f:
        classifier = pickle.load(f)

    X_test_vec = vectorizer.transform(X_test)
    y_pred = classifier.predict(X_test_vec)

    acc = accuracy_score(y_test, y_pred)
    classes = classifier.classes_

    print(f"\nOverall Test Accuracy: {acc * 100:.2f}% ({accuracy_score(y_test, y_pred, normalize=False)} / {len(y_test)})")
    print("\nPer-Class Precision, Recall, and F1-Score:")
    print("-" * 70)
    print(classification_report(y_test, y_pred, digits=4))

    print("Confusion Matrix:")
    print("-" * 70)
    cm = confusion_matrix(y_test, y_pred, labels=classes)
    cm_df = pd.DataFrame(cm, index=[f"True: {c}" for c in classes], columns=[f"Pred: {c}" for c in classes])
    print(cm_df.to_string())

    return {
        "accuracy": acc,
        "test_size": len(y_test),
        "confusion_matrix": cm,
        "classes": list(classes)
    }


def _report_priority(name: str, y_true, y_pred):
    labels = ["high", "medium", "low"]
    print(f"\n--- {name}: accuracy {accuracy_score(y_true, y_pred) * 100:.1f}% "
          f"({accuracy_score(y_true, y_pred, normalize=False)}/{len(y_true)}) ---")
    print(classification_report(y_true, y_pred, labels=labels, digits=3, zero_division=0))
    cm = pd.DataFrame(confusion_matrix(y_true, y_pred, labels=labels),
                      index=[f"True: {l}" for l in labels], columns=[f"Pred: {l}" for l in labels])
    print(cm.to_string())


def evaluate_priority_split():
    """Score priority methods on the 20% of data/priority_labelled.csv the model never saw"""
    print("\n" + "=" * 70)
    print(" 2. PRIORITY CLASSIFIER: HELD-OUT SPLIT OF data/priority_labelled.csv")
    print("=" * 70)

    df = load_data()
    X_train, X_test, y_train, y_test = split_data(df)
    print(f"Rows: {len(df)} {df['priority'].value_counts().to_dict()}  Train={len(X_train)} Test={len(X_test)}")

    # A fresh model fitted on the training split only (the saved model has seen all rows)
    params = choose_hyperparameters(X_train, y_train)
    print(f"Settings chosen by 5-fold cross-validation on the training split: {params}")
    model = build_pipeline().set_params(**params).fit(X_train, y_train)

    ml_pred = list(model.predict(X_test))
    combined = ["high" if has_safety_hazard(t) else p for t, p in zip(X_test, ml_pred)]
    keywords = [detect_priority_by_keywords(t) for t in X_test]

    _report_priority("Keyword rules only (old method)", y_test, keywords)
    _report_priority("TF-IDF + Logistic Regression only", y_test, ml_pred)
    _report_priority("Combined: model + safety rules (used by the API)", y_test, combined)

    folds = StratifiedKFold(n_splits=5, shuffle=True, random_state=RANDOM_STATE)
    scores = cross_val_score(build_pipeline().set_params(**params), df["text"], df["priority"], cv=folds)
    print(f"\n5-fold cross-validation, model only, all {len(df)} rows: "
          f"{scores.mean() * 100:.1f}% +/- {scores.std() * 100:.1f}%")


def check_for_leakage(samples: list):
    """Report near-copies between the training file and the benchmark files, without printing them"""
    train_texts = load_data()["text"].str.lower().tolist()
    print("\nOverlap check (training rows vs benchmark rows, similarity >= 90):")
    for path in samples:
        if os.path.exists(path):
            bench = pd.read_csv(path)["text"].str.lower().tolist()
            near = sum(1 for b in bench if process.extractOne(b, train_texts, scorer=fuzz.ratio, score_cutoff=90))
            print(f"  {os.path.basename(path)}: {near} of {len(bench)} benchmark rows have a near-copy in training")


def evaluate_realistic_samples(samples_path: str):
    """Evaluate full NLP pipeline on a sample CSV benchmark"""
    filename = os.path.basename(samples_path)
    print("\n" + "=" * 70)
    print(f" BENCHMARK EVALUATION ({filename})")
    print("=" * 70)

    if not os.path.exists(samples_path):
        print(f"Error: Samples file not found at {samples_path}")
        return None

    df_samples = pd.read_csv(samples_path).fillna("")
    print(f"Loaded {len(df_samples)} realistic test samples.")

    # Fetch room & asset lists from MySQL if available
    rooms_list = []
    assets_list = []
    try:
        from app.db import get_mysql_connection
        conn = get_mysql_connection()
        cur = conn.cursor()
        cur.execute("SELECT room_id, room_no, name FROM room")
        rooms_list = cur.fetchall()
        cur.execute("SELECT asset_id, name FROM asset")
        assets_list = cur.fetchall()
        cur.close()
        conn.close()
        print(f"Connected to DB: loaded {len(rooms_list)} rooms and {len(assets_list)} assets for fuzzy matching.")
    except Exception as e:
        print(f"Warning: Database connection not available for live room/asset fetch: {e}")

    cat_correct = 0
    prio_correct = 0
    room_correct = 0
    asset_correct = 0
    total = len(df_samples)

    results = []
    expected_priorities, predicted_priorities = [], []

    for idx, row in df_samples.iterrows():
        text = row['text']
        exp_cat = str(row['expected_category']).strip().lower()
        exp_prio = str(row['expected_priority']).strip().lower()
        exp_room = str(row['expected_room']).strip()
        exp_asset = str(row['expected_asset']).strip()

        pred = suggest_complaint_details(text, rooms_list=rooms_list, assets_list=assets_list)
        pred_cat = str(pred['predicted_category']).strip().lower()
        pred_prio = str(pred['suggested_priority']).strip().lower()
        pred_room = str(pred.get('detected_room') or "").strip()
        pred_asset = str(pred.get('detected_asset') or "").strip()

        expected_priorities.append(exp_prio)
        predicted_priorities.append(pred_prio)

        is_cat_match = (pred_cat == exp_cat)
        is_prio_match = (pred_prio == exp_prio)

        # Room match: exact or mutual substring/fuzzy
        if not exp_room and not pred_room:
            is_room_match = True
        elif exp_room and pred_room:
            is_room_match = (exp_room.lower() in pred_room.lower() or pred_room.lower() in exp_room.lower())
        else:
            is_room_match = False

        # Asset match: exact or mutual substring/fuzzy
        if not exp_asset and not pred_asset:
            is_asset_match = True
        elif exp_asset and pred_asset:
            is_asset_match = (exp_asset.lower() in pred_asset.lower() or pred_asset.lower() in exp_asset.lower())
        else:
            is_asset_match = False

        if is_cat_match:
            cat_correct += 1
        if is_prio_match:
            prio_correct += 1
        if is_room_match:
            room_correct += 1
        if is_asset_match:
            asset_correct += 1

        results.append({
            "text": text[:45] + "...",
            "cat": f"{pred_cat} (exp: {exp_cat}) {'[OK]' if is_cat_match else '[X]'}",
            "prio": f"{pred_prio} (exp: {exp_prio}) {'[OK]' if is_prio_match else '[X]'}",
            "room": f"{pred_room[:15]} ({exp_room[:15]}) {'[OK]' if is_room_match else '[X]'}",
            "asset": f"{pred_asset[:15]} ({exp_asset[:15]}) {'[OK]' if is_asset_match else '[X]'}",
        })

    print("\nBenchmark Accuracy Summary:")
    print("-" * 70)
    print(f"Category Classification Accuracy: {cat_correct / total * 100:.1f}% ({cat_correct}/{total})")
    print(f"Priority Detection Accuracy:       {prio_correct / total * 100:.1f}% ({prio_correct}/{total})")
    print(f"Room Entity Matching Accuracy:     {room_correct / total * 100:.1f}% ({room_correct}/{total})")
    print(f"Asset Entity Matching Accuracy:    {asset_correct / total * 100:.1f}% ({asset_correct}/{total})")

    # Counts only, so the rows themselves stay out of sight while the model is being worked on
    labels = ["high", "medium", "low"]
    keyword_preds = [detect_priority_by_keywords(t) for t in df_samples['text']]
    print(f"Priority, old keyword rules on the same rows: "
          f"{sum(k == e for k, e in zip(keyword_preds, expected_priorities))}/{total}")
    for name, preds in (("combined model + safety rules", predicted_priorities), ("old keyword rules", keyword_preds)):
        print(f"\nPriority confusion matrix, {name}:")
        cm = pd.DataFrame(confusion_matrix(expected_priorities, preds, labels=labels),
                          index=[f"True: {l}" for l in labels], columns=[f"Pred: {l}" for l in labels])
        print(cm.to_string())

    return {
        "total": total,
        "category_accuracy": cat_correct / total,
        "priority_accuracy": prio_correct / total,
        "room_accuracy": room_correct / total,
        "asset_accuracy": asset_correct / total
    }


def main():
    data_path, model_dir, samples_path = get_data_paths()
    holdout_path = os.path.join(project_root, "tests", "nlp_holdout.csv")
    evaluate_held_out_split(data_path, model_dir)
    evaluate_priority_split()
    check_for_leakage([samples_path, holdout_path])
    print("\n--- DEVELOPMENT BENCHMARK (tests/nlp_samples.csv) ---")
    evaluate_realistic_samples(samples_path)
    if os.path.exists(holdout_path):
        print("\n" + "=" * 70)
        print(" 3. UNBIASED FRESH HOLDOUT EVALUATION (tests/nlp_holdout.csv)")
        print("=" * 70)
        evaluate_realistic_samples(holdout_path)


if __name__ == "__main__":
    main()
