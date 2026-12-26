"""
NLP Model Training Script
Train cross-validated TF-IDF classifier for complaint categorization
"""

import logging
import os
import sys

import pandas as pd
from sklearn.metrics import accuracy_score, classification_report, confusion_matrix

if not __package__:
    sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from nlp.category import compare_and_fit, save_category

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)


DEFAULT_DATA_PATH = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "data", "complaints_labelled.csv"))
DEFAULT_MODEL_PATH = os.path.abspath(os.path.join(os.path.dirname(__file__), "models"))


def load_training_data(csv_path: str = None) -> pd.DataFrame:
    """Load labelled complaint data"""
    if csv_path is None:
        candidates = [
            DEFAULT_DATA_PATH,
            os.path.join("data", "complaints_labelled.csv"),
            os.path.join("..", "data", "complaints_labelled.csv")
        ]
        for candidate in candidates:
            if os.path.exists(candidate):
                csv_path = candidate
                break
        if csv_path is None:
            csv_path = DEFAULT_DATA_PATH

    df = pd.read_csv(csv_path)
    logger.info(f"Loaded {len(df)} training examples from {csv_path}")
    return df


def train_model(df: pd.DataFrame, model_path: str = None):
    """
    Train cross-validated TF-IDF model

    Args:
        df: DataFrame with 'text' and 'category' columns
        model_path: Directory to save trained models
    """
    if model_path is None:
        model_path = DEFAULT_MODEL_PATH

    model, X_test, y_test = compare_and_fit(df)
    y_pred = model.predict(X_test)
    accuracy = accuracy_score(y_test, y_pred)
    logger.info("Category accuracy on original test split: %.4f", accuracy)
    logger.info("Classification report:\n%s", classification_report(y_test, y_pred))
    logger.info("Confusion matrix:\n%s", confusion_matrix(y_test, y_pred))
    save_category(model, model_path)

    logger.info(f"Models saved to {model_path}")

    return accuracy, classification_report(y_test, y_pred, output_dict=True)


if __name__ == '__main__':
    # Load data
    df = load_training_data()

    # Train model
    accuracy, report = train_model(df)

    # Train the priority classifier on its own dataset
    from nlp.train_priority import train_and_save
    print(f"Priority model settings: {train_and_save()}")

    print("\n" + "="*60)
    print("NLP Model Training Complete")
    print("="*60)
    print(f"Overall Accuracy: {accuracy:.2%}")
    print("\nPer-category performance:")
    for category, metrics in report.items():
        if isinstance(metrics, dict):
            print(f"  {category}: precision={metrics['precision']:.2%}, "
                  f"recall={metrics['recall']:.2%}, f1={metrics['f1-score']:.2%}")
