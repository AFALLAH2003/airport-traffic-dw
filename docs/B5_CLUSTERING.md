# B5: clustering of the airports (K-Means)

Task B5 of the brief: group the airports by traffic profile (Python, K-Means). Deliverable: the airport clusters and charts.

Script: `mining/b5_clustering_kmeans.py`. Results: `mining/output/`.

## 1. Idea

K-Means puts similar airports in the same group. Each airport is described by a few numbers (its "profile"), and the algorithm looks for k groups where the airports of a group are close to each other. We have to choose the profile, prepare the numbers, choose k, and then explain what each group means.

## 2. Input

`clean/features_aeroports_kmeans.csv`, built by `build_clean_data.py`: one row per airport, computed on the observed months since 2023 (estimated months are not used). Only the airports with `include_in_clustering = 1` are clustered: at least 24 recent months and at least 1,000 passengers per month. That gives 19 airports. Bouarfa (6 months), Es-Smara (12 months) and Benslimane (19 passengers per month) are left out, and they appear in the result file with the label "Not clustered".

## 3. The profile of an airport (5 features)

| Feature | What it tells | Preparation |
|---|---|---|
| `log_passengers` | size of the airport | logarithm of the average monthly passengers |
| `share_international` | international or domestic airport | the empty values (Tan-Tan, Zagora) are set to 0 |
| `seasonality_summer_index` | summer peak: July and August compared with the average month | none |
| `pax_per_movement` | passengers per flight, so the size of the aircraft | none |
| `log_cargo` | cargo traffic | logarithm of (average monthly cargo in tonnes + 1) |

Why the logarithm: the traffic is very unequal (Casablanca 914,000 passengers per month, Tan-Tan 1,086). Without it, Casablanca alone would decide the groups.

Why the standardisation (`StandardScaler`): K-Means uses distances. Passengers are in hundreds of thousands and a share is between 0 and 1, so without it only the passengers would count. Each feature is rescaled to mean 0 and standard deviation 1.

Features left out on purpose:
- `avg_monthly_movements` is almost the same information as the passengers.
- `recovery_2025_vs_2019` has extreme values for airports that had almost no traffic in 2019 (Beni Mellal 91 times, Tetouan 9.5 times), and 2 airports have no value.
- `growth_2025_vs_2024` is a short-term change, not a profile.

The two last ones stay in the result file for information.

## 4. Choice of k

K-Means has to be told the number of groups. We tried k from 2 to 6 (`mining/output/b5_choice_of_k.png`):

| k | Inertia | Silhouette |
|---|---|---|
| 2 | 54.0 | 0.351 |
| 3 | 34.9 | 0.343 |
| 4 | 25.2 | 0.353 |
| **5** | **17.9** | **0.402** |
| 6 | 12.0 | 0.421 |

- Inertia measures how tight the groups are, and it always decreases when k grows, so alone it does not decide.
- Silhouette measures how well the groups are separated (1 is perfect). It stays at about 0.35 for k = 2 to 4 and increases at k = 5.
- k = 6 gives a similar silhouette (+0.02) but groups of 2 to 4 airports that are hard to explain.
- We also checked the stability. With k = 5 the groups are the same when the empty international shares are set to the median instead of 0 (agreement 1.0, adjusted Rand index), and the same with other random starts (0.98). With k = 4 the agreement falls to 0.74.

So k = 5. The silhouette values are modest (0.40): the airports form a continuous range more than separate blocks, and the number of airports is small (19). The groups should be read as a useful classification, not as a sharp separation.

## 5. Result

| Cluster | Airports | Average passengers per month | International share | Summer peak | Passengers per flight | Cargo (t/month) |
|---|---|---|---|---|---|---|
| 1 Major international airports | CMN RAK AGA TNG FEZ RBA | 412,233 | 0.91 | 1.13 | 139 | 1,327 |
| 2 Seasonal summer airports | NDR OUD AHU | 65,323 | 0.83 | 1.63 | 122 | 8 |
| 3 Regional domestic airports | EUN VIL ERH | 19,807 | 0.15 | 1.08 | 104 | 6 |
| 4 Small international airports | ESU OZZ TTU BEM | 17,554 | 0.87 | 1.18 | 121 | 0.2 |
| 5 Very small domestic airports | GLN TTA OZG | 1,539 | 0.11 | 1.16 | 35 | 0.4 |

Reading:
1. **Major international airports.** Casablanca, Marrakech, Agadir, Tangier, Fes and Rabat-Sale: large traffic, large aircraft, almost all the cargo.
2. **Seasonal summer airports.** Nador, Oujda and Al Hoceima: the strongest summer peak (63% above the average month). A possible reason is the travel of Moroccans living abroad in summer, but this explanation is not tested with our data.
3. **Regional domestic airports.** Laayoune, Dakhla and Errachidia: medium traffic, mostly domestic.
4. **Small international airports.** Essaouira, Ouarzazate, Tetouan and Beni Mellal: small traffic but mostly international.
5. **Very small domestic airports.** Guelmim, Tan-Tan and Zagora: about 1,000 to 2,500 passengers per month and small aircraft.

The cluster names are given by simple rules on the cluster averages (see `name_clusters` in the script). The numbers are renumbered from the largest cluster (1) to the smallest, so they do not change from one run to another.

Charts: `b5_clusters_map.png` (the airports and their cluster), `b5_cluster_profiles.png` (what makes each cluster different), `b5_choice_of_k.png`.

## 6. Limits

- Only 19 airports: one airport changing group changes the result.
- Beni Mellal has only 30 months of data, and its group (4) is the least sure one.
- For Tan-Tan and Zagora the international share is missing (the reports leave the cell empty), and 0 is used for the clustering. The charts show them with an empty circle. This is an assumption, and it does not change the groups.
- Cargo is dominated by Casablanca (7,394 tonnes per month), even with the logarithm.
- K-Means looks for round groups of similar size. Other methods (hierarchical clustering) could be tried to confirm.

## 7. Files

| File | Content |
|---|---|
| `mining/output/b5_clusters_aeroports.csv` | all 22 airports: cluster, name, features, and a note when the data is weak |
| `mining/output/b5_cluster_profiles.csv` | average of each cluster |
| `mining/output/b5_choice_of_k.png` | chart of the choice of k |
| `mining/output/b5_clusters_map.png` | airports and clusters |
| `mining/output/b5_cluster_profiles.png` | profile of each cluster |

To run it again: `python mining/b5_clustering_kmeans.py` (needs `scikit-learn` and `matplotlib`).
