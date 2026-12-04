# DSC 532 Regression Project: IPEDS 2023

Predicting college graduation rates and public/private control from IPEDS 2023 data in SAS, comparing three models for each question.

**Course:** DSC 532 (UNCW) | **Data:** IPEDS 2023 | **Tool:** SAS Viya

## What's in this repo

| File | What it is |
| --- | --- |
| `DSC532_Regression_Project.sas` | All the code: data setup, leakage removal, six models and the leakage checks |
| `DSC 532 Regression Project Write-Up.pdf` | The write-up: metrics, important variables and interpretation for both questions |

## The two questions

1. **Graduation rate:** predict the 6-year bachelor's graduation rate (`GBA6RTT`) using linear regression, a regression tree and a random forest.
2. **Public vs. private:** predict institutional control using logistic regression, a classification tree and a random forest.

## Results (test set)

**Q1: Graduation rate**

| Model | RMSE (pts) | MAE (pts) | R² | Train R² |
| --- | --- | --- | --- | --- |
| **Random Forest** | **7.86** | **6.04** | **0.775** | 0.872 |
| Linear Regression | 8.04 | 6.06 | 0.764 | 0.781 |
| Regression Tree | 10.00 | 7.68 | 0.635 | 0.753 |

**Q2: Public vs. private**

| Model | AUC | Misclassification | Sensitivity | Specificity | Train AUC |
| --- | --- | --- | --- | --- | --- |
| **Random Forest** | **0.993** | **3.8%** | **0.932** | **0.977** | 0.999 |
| Logistic Regression | 0.964 | 6.6% | 0.919 | 0.942 | 0.973 |
| Classification Tree | 0.962 | 7.4% | 0.888 | 0.945 | 0.991 |

See the write-up for the metric choices, the important variables, the leakage decisions and the interpretation.

## How the code is organized

The SAS file runs top to bottom in numbered steps:

| Step | What it does |
| --- | --- |
| 1 | Merges the 12 IPEDS23 tables and builds the candidate variable lists |
| 2 | Removes leakage variables and creates the 70/30 train/test split |
| 3–5 | Q1 models: linear regression, regression tree, random forest |
| 6–8 | Q2 models: logistic regression, classification tree, random forest |
| 7b, 8b–8d | Q2 leakage checks |

## How to run

1. Point the `libname IPEDS23` statement at your IPEDS23 library.
2. Run `DSC532_Regression_Project.sas` from top to bottom. Each step depends on the ones before it.
