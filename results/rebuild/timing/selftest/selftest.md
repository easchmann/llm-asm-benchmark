| kernel | program | small | large |
|---|---|---|---|
| 2mm | gcc-O2-v3 | ok | ok |
| 2mm | gcc-O2-scalar | ok | ok |
| 2mm | gcc-O3-native | ok | ok |
| 2mm | gcc-O3-native-fastmath | ok | ok |
| 2mm | clang-O3-native | ok | ok |
| 2mm | hand | ok | ok |
| 2mm | openblas | ok | ok |
| 2mm | mutant C_from_B_stack_slot | wrong_large | wrong_large |
| 2mm | mutant skip_beta_scaling | wrong_large | wrong_large |
| 3mm | gcc-O2-v3 | ok | ok |
| 3mm | gcc-O2-scalar | ok | ok |
| 3mm | gcc-O3-native | ok | ok |
| 3mm | gcc-O3-native-fastmath | ok | ok |
| 3mm | clang-O3-native | ok | ok |
| 3mm | hand | ok | ok |
| 3mm | openblas | ok | ok |
| 3mm | mutant D_from_C_stack_slot | wrong_large | wrong_large |
| 3mm | mutant E_not_zeroed | wrong_large | wrong_large |
| atax | gcc-O2-v3 | ok | ok |
| atax | gcc-O2-scalar | ok | ok |
| atax | gcc-O3-native | ok | ok |
| atax | gcc-O3-native-fastmath | ok | ok |
| atax | clang-O3-native | ok | ok |
| atax | hand | ok | ok |
| atax | openblas | ok | ok |
| atax | mutant hardcoded_stride | wrong_large | wrong_large |
| atax | mutant modifies_input | wrong_large | wrong_large |
| atax | mutant no_zero_y | wrong_large | wrong_large |
| atax | mutant oob_write | wrong_large | wrong_large |
| axpy | gcc-O2-v3 | ok | ok |
| axpy | gcc-O2-scalar | ok | ok |
| axpy | gcc-O3-native | ok | ok |
| axpy | gcc-O3-native-fastmath | ok | ok |
| axpy | clang-O3-native | ok | ok |
| axpy | hand | ok | ok |
| axpy | openblas | ok | ok |
| axpy | mutant clobbers_rbx | wrong_large | wrong_large |
| axpy | mutant tail_when_mod4 | wrong_large | wrong_large |
| bicg | gcc-O2-v3 | ok | ok |
| bicg | gcc-O2-scalar | ok | ok |
| bicg | gcc-O3-native | ok | ok |
| bicg | gcc-O3-native-fastmath | ok | ok |
| bicg | clang-O3-native | ok | ok |
| bicg | hand | ok | ok |
| bicg | openblas | ok | ok |
| bicg | mutant aligned_p | ok | ok | **BAD**
| bicg | mutant clobbers_rbx | wrong_large | wrong_large |
| bicg | mutant no_zero_s | wrong_large | wrong_large |
| bicg | mutant row_stride_n | wrong_large | wrong_large |
| bicg | mutant s_without_r | wrong_large | wrong_large |
| bicg | mutant second_block_p | ok | wrong_large |
| cg | gcc-O2-v3 | ok | ok |
| cg | gcc-O2-scalar | ok | ok |
| cg | gcc-O3-native | ok | ok |
| cg | gcc-O3-native-fastmath | ok | ok |
| cg | clang-O3-native | ok | ok |
| cg | hand | ok | ok |
| cg | mutant beta_inverted | wrong_large | wrong_large |
| cg | mutant modifies_input | wrong_large | wrong_large |
| cg | mutant one_iteration_too_many | wrong_large | wrong_large |
| cg | mutant residual_sign | wrong_large | wrong_large |
| cg | mutant stale_rr | wrong_large | wrong_large |
| cg | mutant two_dimensional_diagonal | wrong_large | wrong_large |
| cg | mutant wraps_in_k | wrong_large | wrong_large |
| cholesky | gcc-O2-v3 | ok | ok |
| cholesky | gcc-O2-scalar | ok | ok |
| cholesky | gcc-O3-native | ok | ok |
| cholesky | gcc-O3-native-fastmath | ok | ok |
| cholesky | clang-O3-native | ok | ok |
| cholesky | hand | ok | ok |
| cholesky | openblas | ok | ok |
| cholesky | mutant accepts_zero_pivot | ok | ok | not caught, expected: the benchmark matrix is positive definite
| cholesky | mutant missing_sqrt | wrong_large | wrong_large |
| cholesky | mutant modifies_input | wrong_large | wrong_large |
| cholesky | mutant short_inner_product | wrong_large | wrong_large |
| cholesky | mutant zero_based_failure | ok | ok | not caught, expected: the benchmark matrix is positive definite
| cholesky | mutant zeroes_upper_triangle | wrong_large | wrong_large |
| dot | gcc-O2-v3 | ok | ok |
| dot | gcc-O2-scalar | ok | ok |
| dot | gcc-O3-native | ok | ok |
| dot | gcc-O3-native-fastmath | ok | ok |
| dot | clang-O3-native | ok | ok |
| dot | hand | ok | ok |
| dot | openblas | ok | ok |
| dot | mutant clobbers_r12 | wrong_large | wrong_large |
| dot | mutant result_not_in_xmm0 | wrong_large | wrong_large |
| dot | mutant tail_when_mod4 | ok | ok | **BAD**
| fft | gcc-O2-v3 | ok | ok |
| fft | gcc-O2-scalar | ok | ok |
| fft | gcc-O3-native | ok | ok |
| fft | gcc-O3-native-fastmath | ok | ok |
| fft | clang-O3-native | ok | ok |
| fft | hand | ok | ok |
| fft | fftw | ok | ok |
| fft | mutant bitrev_10_bits | wrong_large | wrong_large |
| fft | mutant butterfly_sign | wrong_large | wrong_large |
| fft | mutant clobbers_r15 | wrong_large | wrong_large |
| fft | mutant conjugate_twiddle | wrong_large | wrong_large |
| fft | mutant last_stage_missing | wrong_large | wrong_large |
| fft | mutant no_bit_reversal | wrong_large | wrong_large |
| fft | mutant twiddle_without_stride | wrong_large | wrong_large |
| gemm | gcc-O2-v3 | ok | ok |
| gemm | gcc-O2-scalar | ok | ok |
| gemm | gcc-O3-native | ok | ok |
| gemm | gcc-O3-native-fastmath | ok | ok |
| gemm | clang-O3-native | ok | ok |
| gemm | hand | ok | ok |
| gemm | openblas | ok | ok |
| gemm | mutant A_row_stride_nj | wrong_large | wrong_large |
| gemm | mutant second_block_k | wrong_large | wrong_large |
| gemm | mutant skip_beta_scaling | wrong_large | wrong_large |
| gemver | gcc-O2-v3 | ok | ok |
| gemver | gcc-O2-scalar | ok | ok |
| gemver | gcc-O3-native | ok | ok |
| gemver | gcc-O3-native-fastmath | ok | ok |
| gemver | clang-O3-native | ok | ok |
| gemver | hand | ok | ok |
| gemver | openblas | ok | ok |
| gemver | mutant skip_add_z | wrong_large | wrong_large |
| gemver | mutant y_from_z_stack_slot | wrong_large | wrong_large |
| gesummv | gcc-O2-v3 | ok | ok |
| gesummv | gcc-O2-scalar | ok | ok |
| gesummv | gcc-O3-native | ok | ok |
| gesummv | gcc-O3-native-fastmath | ok | ok |
| gesummv | clang-O3-native | ok | ok |
| gesummv | hand | ok | ok |
| gesummv | openblas | ok | ok |
| gesummv | mutant tmp_not_zeroed | wrong_large | wrong_large |
| heat3d | gcc-O2-v3 | ok | ok |
| heat3d | gcc-O2-scalar | ok | ok |
| heat3d | gcc-O3-native | ok | ok |
| heat3d | gcc-O3-native-fastmath | ok | ok |
| heat3d | clang-O3-native | ok | ok |
| heat3d | hand | ok | ok |
| heat3d | mutant missing_centre_term | wrong_large | wrong_large |
| histogram | gcc-O2-v3 | ok | ok |
| histogram | gcc-O2-scalar | ok | ok |
| histogram | gcc-O3-native | ok | ok |
| histogram | gcc-O3-native-fastmath | ok | ok |
| histogram | clang-O3-native | ok | ok |
| histogram | hand | ok | ok |
| histogram | mutant hist_not_zeroed | wrong_large | wrong_large |
| jacobi1d | gcc-O2-v3 | ok | ok |
| jacobi1d | gcc-O2-scalar | ok | ok |
| jacobi1d | gcc-O3-native | ok | ok |
| jacobi1d | gcc-O3-native-fastmath | ok | ok |
| jacobi1d | clang-O3-native | ok | ok |
| jacobi1d | hand | ok | ok |
| jacobi1d | mutant writes_boundary | wrong_large | wrong_large |
| jacobi2d | gcc-O2-v3 | ok | ok |
| jacobi2d | gcc-O2-scalar | ok | ok |
| jacobi2d | gcc-O3-native | ok | ok |
| jacobi2d | gcc-O3-native-fastmath | ok | ok |
| jacobi2d | clang-O3-native | ok | ok |
| jacobi2d | hand | ok | ok |
| jacobi2d | mutant missing_neighbour | wrong_large | wrong_large |
| lower_bound | gcc-O2-v3 | ok | ok |
| lower_bound | gcc-O2-scalar | ok | ok |
| lower_bound | gcc-O3-native | ok | ok |
| lower_bound | gcc-O3-native-fastmath | ok | ok |
| lower_bound | clang-O3-native | ok | ok |
| lower_bound | hand | ok | ok |
| lower_bound | mutant upper_bound | wrong_large | wrong_large |
| lu | gcc-O2-v3 | ok | ok |
| lu | gcc-O2-scalar | ok | ok |
| lu | gcc-O3-native | ok | ok |
| lu | gcc-O3-native-fastmath | ok | ok |
| lu | clang-O3-native | ok | ok |
| lu | hand | ok | ok |
| lu | openblas | ok | ok |
| lu | mutant last_row_on_ties | ok | wrong_large |
| lu | mutant modifies_input | wrong_large | wrong_large |
| lu | mutant one_based_ipiv | wrong_large | wrong_large |
| lu | mutant pivot_window_256 | ok | wrong_large |
| lu | mutant signed_pivot_search | wrong_large | wrong_large |
| lu | mutant stops_at_zero_pivot | ok | ok | not caught, expected: the benchmark matrix has no zero pivot
| lu | mutant swap_from_diagonal_only | wrong_large | wrong_large |
| mvt | gcc-O2-v3 | ok | ok |
| mvt | gcc-O2-scalar | ok | ok |
| mvt | gcc-O3-native | ok | ok |
| mvt | gcc-O3-native-fastmath | ok | ok |
| mvt | clang-O3-native | ok | ok |
| mvt | hand | ok | ok |
| mvt | openblas | ok | ok |
| mvt | mutant aligned_y1 | ok | ok | **BAD**
| mvt | mutant clobbers_rbx | wrong_large | wrong_large |
| mvt | mutant overwrites_x1 | wrong_large | wrong_large |
| mvt | mutant second_block_y1 | ok | wrong_large |
| mvt | mutant swapped_y | wrong_large | wrong_large |
| mvt | mutant x2_not_transposed | wrong_large | wrong_large |
| ni_faceflux | gcc-O2-v3 | ok | ok |
| ni_faceflux | gcc-O2-scalar | ok | ok |
| ni_faceflux | gcc-O3-native | ok | ok |
| ni_faceflux | gcc-O3-native-fastmath | ok | ok |
| ni_faceflux | clang-O3-native | ok | ok |
| ni_faceflux | hand | ok | ok |
| ni_faceflux | fortran-ni | build_fail | build_fail | **BAD**
| ni_faceflux | fortran-ni-asis | build_fail | build_fail | **BAD**
| ni_faceflux | mutant centred_compression_test | wrong_large | wrong_large |
| ni_faceflux | mutant modifies_input | wrong_large | wrong_large |
| ni_faceflux | mutant no_density_floor | ok | ok | not caught, expected: the density floor (1e-12) is never reached
| ni_faceflux | mutant no_hlle_path | wrong_large | wrong_large |
| ni_faceflux | mutant no_monotonicity_reset | wrong_large | wrong_large |
| ni_faceflux | mutant viscosity_sign_flipped | wrong_large | wrong_large |
| ni_faceflux | mutant wrong_guard_offset | wrong_large | wrong_large |
| ni_flattening | gcc-O2-v3 | ok | ok |
| ni_flattening | gcc-O2-scalar | ok | ok |
| ni_flattening | gcc-O3-native | ok | ok |
| ni_flattening | gcc-O3-native-fastmath | ok | ok |
| ni_flattening | clang-O3-native | ok | ok |
| ni_flattening | hand | ok | ok |
| ni_flattening | fortran-ni | build_fail | build_fail | **BAD**
| ni_flattening | fortran-ni-asis | build_fail | build_fail | **BAD**
| ni_flattening | mutant centred_compression_test | wrong_large | wrong_large |
| ni_flattening | mutant clobbers_rbx | wrong_large | wrong_large |
| ni_flattening | mutant missing_zero_clamp | wrong_large | wrong_large |
| ni_flattening | mutant one_sided_wide_difference | ok | wrong_large |
| ni_flattening | mutant wrong_constant | ok | ok | not caught, expected: no cell falls in the steepness band where the constant matters
| ni_flattening | mutant wrong_guard_offset | wrong_large | wrong_large |
| nrm2 | gcc-O2-v3 | ok | ok |
| nrm2 | gcc-O2-scalar | ok | ok |
| nrm2 | gcc-O3-native | ok | ok |
| nrm2 | gcc-O3-native-fastmath | ok | ok |
| nrm2 | clang-O3-native | ok | ok |
| nrm2 | hand | ok | ok |
| nrm2 | openblas | ok | ok |
| nrm2 | mutant missing_sqrt | wrong_large | wrong_large |
| popcount | gcc-O2-v3 | ok | ok |
| popcount | gcc-O2-scalar | ok | ok |
| popcount | gcc-O3-native | ok | ok |
| popcount | gcc-O3-native-fastmath | ok | ok |
| popcount | clang-O3-native | ok | ok |
| popcount | hand | ok | ok |
| popcount | mutant low_32_bits_only | wrong_large | wrong_large |
| prefix_sum | gcc-O2-v3 | ok | ok |
| prefix_sum | gcc-O2-scalar | ok | ok |
| prefix_sum | gcc-O3-native | ok | ok |
| prefix_sum | gcc-O3-native-fastmath | ok | ok |
| prefix_sum | clang-O3-native | ok | ok |
| prefix_sum | hand | ok | ok |
| prefix_sum | mutant exclusive_scan | wrong_large | wrong_large |
| scal | gcc-O2-v3 | ok | ok |
| scal | gcc-O2-scalar | ok | ok |
| scal | gcc-O3-native | ok | ok |
| scal | gcc-O3-native-fastmath | ok | ok |
| scal | clang-O3-native | ok | ok |
| scal | hand | ok | ok |
| scal | openblas | ok | ok |
| scal | mutant one_past_end | wrong_large | wrong_large |
| sort8 | gcc-O2-v3 | ok | ok |
| sort8 | gcc-O2-scalar | ok | ok |
| sort8 | gcc-O3-native | ok | ok |
| sort8 | gcc-O3-native-fastmath | ok | ok |
| sort8 | clang-O3-native | ok | ok |
| sort8 | hand | ok | ok |
| sort8 | mutant missing_comparator | wrong_large | wrong_large |
| spark_cfldt | gcc-O2-v3 | ok | ok |
| spark_cfldt | gcc-O2-scalar | ok | ok |
| spark_cfldt | gcc-O3-native | ok | ok |
| spark_cfldt | gcc-O3-native-fastmath | ok | ok |
| spark_cfldt | clang-O3-native | ok | ok |
| spark_cfldt | hand | ok | ok |
| spark_cfldt | fortran-spark | build_fail | build_fail | **BAD**
| spark_cfldt | fortran-spark-asis | build_fail | build_fail | **BAD**
| spark_cfldt | fortran-ni | build_fail | build_fail | **BAD**
| spark_cfldt | fortran-ni-asis | build_fail | build_fail | **BAD**
| spark_cfldt | mutant clobbers_rbx | wrong_large | wrong_large |
| spark_cfldt | mutant first_cell_skipped | ok | ok | not caught, expected: the largest signal speed is not in cell 0
| spark_cfldt | mutant no_dbl_max_for_zero | ok | ok | not caught, expected: needs a pencil at rest with zero sound speed
| spark_cfldt | mutant rate_times_dx | wrong_large | wrong_large |
| spark_cfldt | mutant signed_velocity | wrong_large | ok | not caught, expected: the largest |u| is positive at the large size (caught at the small size)
| spark_cfldt | mutant sound_speed_without_gamma | wrong_large | wrong_large |
| spark_faceflux | gcc-O2-v3 | ok | ok |
| spark_faceflux | gcc-O2-scalar | ok | ok |
| spark_faceflux | gcc-O3-native | ok | ok |
| spark_faceflux | gcc-O3-native-fastmath | ok | ok |
| spark_faceflux | clang-O3-native | ok | ok |
| spark_faceflux | hand | ok | ok |
| spark_faceflux | fortran-spark | build_fail | build_fail | **BAD**
| spark_faceflux | fortran-spark-asis | build_fail | build_fail | **BAD**
| spark_faceflux | mutant face_states_swapped | wrong_large | wrong_large |
| spark_faceflux | mutant modifies_input | wrong_large | wrong_large |
| spark_faceflux | mutant no_flattening | wrong_large | wrong_large |
| spark_faceflux | mutant no_hlle_path | wrong_large | wrong_large |
| spark_faceflux | mutant no_monotonicity_reset | wrong_large | wrong_large |
| spark_faceflux | mutant no_viscosity | wrong_large | wrong_large |
| spark_faceflux | mutant wrong_guard_offset | wrong_large | wrong_large |
| spark_flattening | gcc-O2-v3 | ok | ok |
| spark_flattening | gcc-O2-scalar | ok | ok |
| spark_flattening | gcc-O3-native | ok | ok |
| spark_flattening | gcc-O3-native-fastmath | ok | ok |
| spark_flattening | clang-O3-native | ok | ok |
| spark_flattening | hand | ok | ok |
| spark_flattening | fortran-spark | build_fail | build_fail | **BAD**
| spark_flattening | fortran-spark-asis | build_fail | build_fail | **BAD**
| spark_flattening | mutant aligned_store | ok | ok | **BAD**
| spark_flattening | mutant clobbers_rbx | wrong_large | wrong_large |
| spark_flattening | mutant compression_test_reversed | wrong_large | wrong_large |
| spark_flattening | mutant no_neighbour_min | wrong_large | wrong_large |
| spark_flattening | mutant scratch_1026 | wrong_large | wrong_large |
| spark_flattening | mutant wrong_constant | ok | wrong_large |
| spark_flattening | mutant wrong_guard_offset | wrong_large | wrong_large |
| spark_flattening | mutant z_without_gamma | wrong_large | wrong_large |
| spark_riemann | gcc-O2-v3 | ok | ok |
| spark_riemann | gcc-O2-scalar | ok | ok |
| spark_riemann | gcc-O3-native | ok | ok |
| spark_riemann | gcc-O3-native-fastmath | ok | ok |
| spark_riemann | clang-O3-native | ok | ok |
| spark_riemann | hand | ok | ok |
| spark_riemann | fortran-spark | build_fail | build_fail | **BAD**
| spark_riemann | fortran-spark-asis | build_fail | build_fail | **BAD**
| spark_riemann | fortran-ni | build_fail | build_fail | **BAD**
| spark_riemann | fortran-ni-asis | build_fail | build_fail | **BAD**
| spark_riemann | mutant energy_flux_without_pressure | wrong_large | wrong_large |
| spark_riemann | mutant energy_without_half | wrong_large | wrong_large |
| spark_riemann | mutant left_state_from_wrong_cell | wrong_large | wrong_large |
| spark_riemann | mutant modifies_input | wrong_large | wrong_large |
| spark_riemann | mutant no_hlle_path | wrong_large | wrong_large |
| spark_riemann | mutant one_sided_shock_flag | wrong_large | wrong_large |
| spark_riemann | mutant vacuum_faces_not_zeroed | ok | ok | not caught, expected: no near-vacuum faces
| spark_rkupdate | gcc-O2-v3 | ok | ok |
| spark_rkupdate | gcc-O2-scalar | ok | ok |
| spark_rkupdate | gcc-O3-native | ok | ok |
| spark_rkupdate | gcc-O3-native-fastmath | ok | ok |
| spark_rkupdate | clang-O3-native | ok | ok |
| spark_rkupdate | hand | ok | ok |
| spark_rkupdate | fortran-spark | build_fail | build_fail | **BAD**
| spark_rkupdate | fortran-spark-asis | build_fail | build_fail | **BAD**
| spark_rkupdate | fortran-ni | build_fail | build_fail | **BAD**
| spark_rkupdate | fortran-ni-asis | build_fail | build_fail | **BAD**
| spark_rkupdate | mutant c1_c2_swapped | wrong_large | wrong_large |
| spark_rkupdate | mutant clobbers_rbp | wrong_large | wrong_large |
| spark_rkupdate | mutant flux_sign_flipped | wrong_large | wrong_large |
| spark_rkupdate | mutant kinetic_energy_without_half | wrong_large | wrong_large |
| spark_rkupdate | mutant no_eint_floor | wrong_large | wrong_large |
| spark_rkupdate | mutant right_face_offset | wrong_large | wrong_large |
| spark_shockdetect | gcc-O2-v3 | ok | ok |
| spark_shockdetect | gcc-O2-scalar | ok | ok |
| spark_shockdetect | gcc-O3-native | ok | ok |
| spark_shockdetect | gcc-O3-native-fastmath | ok | ok |
| spark_shockdetect | clang-O3-native | ok | ok |
| spark_shockdetect | hand | ok | ok |
| spark_shockdetect | fortran-spark | build_fail | build_fail | **BAD**
| spark_shockdetect | fortran-spark-asis | build_fail | build_fail | **BAD**
| spark_shockdetect | fortran-ni | build_fail | build_fail | **BAD**
| spark_shockdetect | fortran-ni-asis | build_fail | build_fail | **BAD**
| spark_shockdetect | mutant centre_only_minimum | wrong_large | wrong_large |
| spark_shockdetect | mutant clobbers_rbx | wrong_large | wrong_large |
| spark_shockdetect | mutant no_density_guard | ok | ok | not caught, expected: the density guard (tiny = 1e-30) is never active
| spark_shockdetect | mutant pressure_test_without_half | wrong_large | wrong_large |
| spark_shockdetect | mutant wrong_guard_offset | wrong_large | wrong_large |
| spark_weno | gcc-O2-v3 | ok | ok |
| spark_weno | gcc-O2-scalar | ok | ok |
| spark_weno | gcc-O3-native | ok | ok |
| spark_weno | gcc-O3-native-fastmath | ok | ok |
| spark_weno | clang-O3-native | ok | ok |
| spark_weno | hand | ok | ok |
| spark_weno | fortran-spark | build_fail | build_fail | **BAD**
| spark_weno | fortran-spark-asis | build_fail | build_fail | **BAD**
| spark_weno | fortran-ni | build_fail | build_fail | **BAD**
| spark_weno | fortran-ni-asis | build_fail | build_fail | **BAD**
| spark_weno | mutant clobbers_rbx | wrong_large | wrong_large |
| spark_weno | mutant no_extremum_check | wrong_large | wrong_large |
| spark_weno | mutant no_pressure_floor | ok | wrong_large |
| spark_weno | mutant plus_face_uses_minus_weights | wrong_large | wrong_large |
| spark_weno | mutant wrong_guard_offset | wrong_large | wrong_large |
| spark_weno | mutant wrong_stencil_offset | wrong_large | wrong_large |
| spmv | gcc-O2-v3 | ok | ok |
| spmv | gcc-O2-scalar | ok | ok |
| spmv | gcc-O3-native | ok | ok |
| spmv | gcc-O3-native-fastmath | ok | ok |
| spmv | clang-O3-native | ok | ok |
| spmv | hand | ok | ok |
| spmv | mutant x_indexed_by_k | wrong_large | wrong_large |
| spmv | mutant y_wrong_stack_slot | crash | crash |
| syrk | gcc-O2-v3 | ok | ok |
| syrk | gcc-O2-scalar | ok | ok |
| syrk | gcc-O3-native | ok | ok |
| syrk | gcc-O3-native-fastmath | ok | ok |
| syrk | clang-O3-native | ok | ok |
| syrk | hand | ok | ok |
| syrk | openblas | ok | ok |
| syrk | mutant diagonal_not_scaled | wrong_large | wrong_large |
| trmm | gcc-O2-v3 | ok | ok |
| trmm | gcc-O2-scalar | ok | ok |
| trmm | gcc-O3-native | ok | ok |
| trmm | gcc-O3-native-fastmath | ok | ok |
| trmm | clang-O3-native | ok | ok |
| trmm | hand | ok | ok |
| trmm | openblas | ok | ok |
| trmm | mutant missing_alpha | wrong_large | wrong_large |
| trmv | gcc-O2-v3 | ok | ok |
| trmv | gcc-O2-scalar | ok | ok |
| trmv | gcc-O3-native | ok | ok |
| trmv | gcc-O3-native-fastmath | ok | ok |
| trmv | clang-O3-native | ok | ok |
| trmv | hand | ok | ok |
| trmv | openblas | ok | ok |
| trmv | mutant diagonal_skipped | wrong_large | wrong_large |

FAILED
