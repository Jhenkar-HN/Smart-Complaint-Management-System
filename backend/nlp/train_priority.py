"""
Priority classifier training: TF-IDF + Logistic Regression on data/priority_labelled.csv.

The evaluation model is fitted on 80% of the file and scored on the other 20%.
The saved model is then refitted on all rows, because that is the one the API should use.
tests/nlp_holdout.csv and tests/nlp_samples.csv are never read here.
"""

import os
import pickle

import pandas as pd
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.linear_model import LogisticRegression
from sklearn.model_selection import GridSearchCV, StratifiedKFold, train_test_split
from sklearn.pipeline import Pipeline

PRIORITY_DATA_PATH = os.path.abspath(
    os.path.join(os.path.dirname(__file__), "..", "..", "data", "priority_labelled.csv")
)
MODEL_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), "models"))
PRIORITY_MODEL_FILE = "priority_classifier.pkl"
RANDOM_STATE = 42


def build_pipeline(C: float = 1.0, ngram_max: int = 2) -> Pipeline:
    # No stop-word list: words like "no", "not" and "keeps" carry urgency information here
    return Pipeline([
        ("tfidf", TfidfVectorizer(ngram_range=(1, ngram_max), sublinear_tf=True, min_df=1)),
        ("clf", LogisticRegression(C=C, class_weight="balanced", max_iter=2000, random_state=RANDOM_STATE)),
    ])


def load_data(path: str = PRIORITY_DATA_PATH) -> pd.DataFrame:
    return pd.read_csv(path)


def split_data(df: pd.DataFrame):
    return train_test_split(
        df["text"], df["priority"], test_size=0.2, random_state=RANDOM_STATE, stratify=df["priority"]
    )


def choose_hyperparameters(X_train, y_train) -> dict:
    """Pick settings by cross-validation on the training split only."""
    search = GridSearchCV(
        build_pipeline(),
        {"clf__C": [0.5, 1, 3, 10, 30], "tfidf__ngram_range": [(1, 1), (1, 2), (1, 3)]},
        cv=StratifiedKFold(n_splits=5, shuffle=True, random_state=RANDOM_STATE),
        scoring="accuracy",
    )
    search.fit(X_train, y_train)
    return search.best_params_


def train_and_save(model_dir: str = MODEL_DIR) -> dict:
    df = load_data()
    X_train, _, y_train, _ = split_data(df)
    params = choose_hyperparameters(X_train, y_train)

    model = build_pipeline().set_params(**params)
    model.fit(df["text"], df["priority"])

    os.makedirs(model_dir, exist_ok=True)
    with open(os.path.join(model_dir, PRIORITY_MODEL_FILE), "wb") as f:
        pickle.dump({"model": model, "params": params}, f)
    return params


if __name__ == "__main__":
    chosen = train_and_save()
    print(f"Priority model trained on {len(load_data())} rows with {chosen}")
    print(f"Saved to {os.path.join(MODEL_DIR, PRIORITY_MODEL_FILE)}")
