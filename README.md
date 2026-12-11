# Rat Left-Ventricular Endocardial Geometry
### MATLAB mesh motion for Ansys Fluent: from imaging slices to a moving-wall simulation

---

## Video: mapped wall motion over one cardiac cycle

<!-- To make the video play on the page: click the pencil icon, drag the .mp4 into this spot, and save. -->

**[Watch the mapped Fluent-node motion, T1 to T27](outputs/04_mapped_fluent_csv/Fluent_Mapped_Motion_T1_to_T27.mp4)**

The animation shows the Fluent wall nodes moving through one cardiac cycle (27 timesteps). It is produced by code A4.

---

## What this project does

Rebuilds the left-ventricular (LV) endocardial surface of a rat from speckle-tracking imaging, creates its motion over one cardiac cycle with MATLAB, and drives that motion in Ansys Fluent with a UDF. Parametric analyses then give flow velocity and vorticity.

**Tools:** 3D Slicer, MATLAB, 3-matic, Blender, Ansys Fluent (C UDF)

**Timepoints:** T1 = mid-systole, T9 = start of diastole, T27 = start of systole of the next cycle.

---

## Pipeline at a glance

| Step | What happens | Tool / script | Output |
|---|---|---|---|
| 1 | Extract short-axis slices at T1, T9, T27 | 3D Slicer (manual) | Slice STLs |
| 2 | Smooth each slice into a fitted ellipse | `01_segmentation_to_ellipses/A1_Normalizing_STL_ellipses.m` | Smoothed ellipse STL |
| 3 | Rebuild the full LV geometry | 3-matic (Wrap) | Full LV STLs for T1, T9, T27 |
| 4 | Create T01 to T27 meshes with identical nodes | `02_time_series_interpolation/A2_interpolate_T1_T9_T27_consistent_meshes_2.m` | 27 STLs |
| 5 | Compute node displacement per timestep | `03_stl_to_displacement_csv/A3_stl_sequence_to_displacement_csv.m` | 27 CSVs |
| 6 | Map displacement onto the Fluent mesh (m) | `04_map_to_fluent/A4_Mapping_Displacement_to_Fluent.m` | Mapped CSVs and video |
| 7 | Write the trajectory matrix and load it in Fluent | `05_trajectory_matrix/A5_write_trajectory_matrix_Sept_2026.m`, `06_fluent_udf/Move_By_File_Membrane.c` | `.dat` matrix, moving mesh |
| 8 | Parametric analyses | Ansys Fluent | Velocity and vorticity at apical, mid and basal sections |

---

## How each step works

**1. Slice extraction.** Short-axis slices were extracted manually from speckle-tracking imaging for T1, T9 and T27 and exported from 3D Slicer as STLs.

**2. Ellipse normalization (A1).** A1 voxelizes each slice STL and turns every top-view slice into a smoother fitted ellipse centered on that slice's centroid.

**3. Geometry reconstruction (3-matic).** The Wrap feature rebuilds the whole geometry from the ellipse slices. The slices are then deleted, so none remain inside the geometry.

**4. Time series (A2).** A2 casts rays from the centroid onto the T1, T9 and T27 STLs, using one shared icosphere template, so every mesh has the same nodes and triangles. It then blends T1 to T9 and T9 to T27 with linear (equal-step) interpolation to create T01 to T27. It assumes each surface is roughly star-shaped about its center.

**5. Displacement CSVs (A3).** A3 does no interpolation. For each timestep it writes node positions and the displacement to the next timestep (dX = X(next) - X(current), same for dY and dZ). T27 is set to zero.

**6. Mapping to Fluent (A4).**
- LV caps (aortic and mitral valve) are added to the T1 STL in Blender. The caps stay fixed.
- The Fluent mesh is exported as `.msh` (m), and the moving-wall node coordinates as a text file (node number, x, y, z, in m).
- A4 converts the displacements from mm to m, then maps them onto the fixed Fluent nodes by inverse-distance weighting (4 nearest nodes, power 2), accumulated from T1.
- A4 animates the mapped motion for visual checking (the video above).

**7. Trajectory matrix and UDF (A5 and C).** A5 writes one row per timestep with the columns x1, y1, z1, ..., xn, yn, zn (m), after one header row of node IDs. The UDF `Move_By_File_Membrane.c` reads this matrix and moves the membrane nodes in Fluent. A substitute matrix is kept as a backup (see Acknowledgment).

**8. Parametric analyses.** Performed to obtain flow velocity and vorticity at the apical, mid and basal sections. *(Details to be added.)*

---

## Input and output files by code

All paths are relative to the repository root. Each script also lists its locations in a comment block at the top.

| Code | Input | Output |
|---|---|---|
| **A1** | `data/T27_Segmentation/Segmentation_Segment_1.stl` (for T1 and T9, use `data/T1_Segmentation/` or `data/T9_Segmentation/`) | `outputs/01_ellipse_normalized/T27/`: `Normalized_Segment01_Ellipses.stl`, `..._Smoothed.stl`, `.csv`, `original_vs_normalized_ellipses.png` |
| **3-matic** (manual) | Smoothed ellipse STL from `outputs/01_ellipse_normalized/` | `data/reconstructed_stl/T1.stl`, `T9.stl`, `T27.stl` |
| **A2** | `data/reconstructed_stl/T1.stl`, `T9.stl`, `T27.stl` | `outputs/02_consistent_mesh_stls/`: `T01_consistent_mesh.stl` to `T27_consistent_mesh.stl`, `mesh_sequence_T1_to_T27.mat`, `centered_source_T*.stl` |
| **A3** | `outputs/02_consistent_mesh_stls/` | `outputs/03_displacement_csvs/`: `T01_nodes_and_displacement.csv` to `T27_...csv`, `stl_to_csv_manifest.csv` |
| **A4** | `outputs/03_displacement_csvs/` (mm) and `data/Meters_Moving_Wall_Mesh_STL1.txt` (m) | `outputs/04a_converted_csvs_m/`: converted CSVs. `outputs/04_mapped_fluent_csv/`: `Fluent_T01_mapped_displacement_m.csv` to `T27`, mapping audit files, and the video `Fluent_Mapped_Motion_T1_to_T27.mp4` |
| **A5** | `outputs/04_mapped_fluent_csv/Fluent_T01..T27_mapped_displacement_m.csv` | `outputs/04_mapped_fluent_csv/scaled_displacement_trajectory_matrix_01to27.dat` (28 rows x 3903 columns) |
| **UDF** | `Trajectory_Matrix.dat` in the Fluent working directory (the A5 matrix or the substitute, renamed) | None written; moves the membrane nodes in Fluent |

---

## Repository layout
```
README.md
01_segmentation_to_ellipses/     A1
02_time_series_interpolation/    A2
03_stl_to_displacement_csv/      A3
04_map_to_fluent/                A4
05_trajectory_matrix/            A5
06_fluent_udf/                   Move_By_File_Membrane.c
data/                            input STLs and the Fluent node file
outputs/                         generated files, including both trajectory matrices
```
A1 and A5 build their paths from the repository root. A2, A3 and A4 open dialogs, so select the folders listed above.

---

## Requirements
- MATLAB with the Image Processing Toolbox
- `inpolyhedron` (MATLAB File Exchange), required by A1
- Ansys Fluent, 3D Slicer, 3-matic, Blender

---

## Acknowledgment
The substitute trajectory matrix (`Trajectory_Matrix_RBF_Substitute_T01_to_T27.dat`) and the code that generated it are owned by **M.D. Ajwad Mohimin**, PhD Student, Biomedical Department, Texas A&M University (TAMU). It is stored in `outputs/04_mapped_fluent_csv/` as a backup in case the UDF does not work with the A5 output.
