"""RFM scoring and segments (business rules section 8).

Same logic as notebooks/rfm_segmentation.ipynb, packaged so src/export.py can reuse it.
If you change the rules, change both (src/export.py asserts the notebook's segment sizes).
"""
import numpy as np
import pandas as pd

REFERENCE_DATE = pd.Timestamp("2018-09-01")   # day after the analysis window

SEGMENT_ORDER = [
    "Champions",
    "Loyal, lapsing",
    "Promising big spenders",
    "New low spenders",
    "At-risk big spenders",
    "Hibernating",
    "Lost",
]


def score_customers(customers: pd.DataFrame) -> pd.DataFrame:
    """Add recency_days, r_score, m_score, is_repeat and segment.

    Expects one row per customer with columns last_order (timestamp), frequency
    (number of in-scope orders) and monetary (revenue, R$).
    """
    df = customers.copy()
    df["recency_days"] = (REFERENCE_DATE - df["last_order"]).dt.days
    # Quintiles cut on values: equal values always get the same score.
    df["r_score"] = pd.qcut(df["recency_days"], 5, labels=[5, 4, 3, 2, 1]).astype(int)
    df["m_score"] = pd.qcut(df["monetary"], 5, labels=[1, 2, 3, 4, 5]).astype(int)
    # Frequency is a flag, not a quintile: 97% of customers have exactly 1 order.
    df["is_repeat"] = df["frequency"] >= 2

    r, m, repeat = df["r_score"], df["m_score"], df["is_repeat"]
    rules = [                                   # first match wins
        repeat & (r >= 4),                      # Champions
        repeat,                                 # Loyal, lapsing
        (r >= 4) & (m >= 4),                    # Promising big spenders
        r >= 4,                                 # New low spenders
        (r >= 2) & (m >= 4),                    # At-risk big spenders
        r >= 2,                                 # Hibernating
    ]
    df["segment"] = np.select(rules, SEGMENT_ORDER[:-1], default=SEGMENT_ORDER[-1])
    return df
