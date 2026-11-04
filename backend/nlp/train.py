"""
NLP Model Training Script
Train TF-IDF + Logistic Regression classifier for complaint categorization
"""

import pandas as pd
import pickle
import os
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.linear_model import LogisticRegression
from sklearn.model_selection import train_test_split
from sklearn.metrics import classification_report, confusion_matrix, accuracy_score
import logging

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)


def load_training_data(csv_path: str = "data/complaints_labelled.csv") -> pd.DataFrame:
    """Load labelled complaint data"""
    df = pd.read_csv(csv_path)
    logger.info(f"Loaded {len(df)} training examples")
    return df


def train_model(df: pd.DataFrame, model_path: str = "nlp/models"):
    """
    Train TF-IDF + Logistic Regression model

    Args:
        df: DataFrame with 'text' and 'category' columns
        model_path: Directory to save trained models
    """
    # Split data
    X_train, X_test, y_train, y_test = train_test_split(
        df['text'], df['category'],
        test_size=0.2,
        random_state=42,
        stratify=df['category']
    )

    logger.info(f"Training set: {len(X_train)}, Test set: {len(X_test)}")

    # Create TF-IDF vectorizer
    vectorizer = TfidfVectorizer(
        max_features=500,
        ngram_range=(1, 2),
        min_df=2,
        stop_words='english'
    )

    # Fit vectorizer and transform training data
    X_train_vec = vectorizer.fit_transform(X_train)
    X_test_vec = vectorizer.transform(X_test)

    logger.info(f"Vocabulary size: {len(vectorizer.vocabulary_)}")

    # Train Logistic Regression classifier
    classifier = LogisticRegression(
        max_iter=1000,
        random_state=42,
        class_weight='balanced'
    )
    classifier.fit(X_train_vec, y_train)

    logger.info("Model trained successfully")

    # Evaluate
    y_pred = classifier.predict(X_test_vec)
    accuracy = accuracy_score(y_test, y_pred)

    logger.info(f"\nAccuracy: {accuracy:.4f}")
    logger.info(f"\nClassification Report:\n{classification_report(y_test, y_pred)}")
    logger.info(f"\nConfusion Matrix:\n{confusion_matrix(y_test, y_pred)}")

    # Save models
    os.makedirs(model_path, exist_ok=True)

    with open(os.path.join(model_path, 'vectorizer.pkl'), 'wb') as f:
        pickle.dump(vectorizer, f)

    with open(os.path.join(model_path, 'classifier.pkl'), 'wb') as f:
        pickle.dump(classifier, f)

    logger.info(f"Models saved to {model_path}")

    return accuracy, classification_report(y_test, y_pred, output_dict=True)


if __name__ == '__main__':
    # Load data
    df = load_training_data()

    # Train model
    accuracy, report = train_model(df)

    print("\n" + "="*60)
    print("NLP Model Training Complete")
    print("="*60)
    print(f"Overall Accuracy: {accuracy:.2%}")
    print("\nPer-category performance:")
    for category, metrics in report.items():
        if isinstance(metrics, dict):
            print(f"  {category}: precision={metrics['precision']:.2%}, "
                  f"recall={metrics['recall']:.2%}, f1={metrics['f1-score']:.2%}")
