## Known good code and mutants against the original and the held-out drivers

| kernel | set | program | original driver | held-out driver | NaN guard |
|---|---|---|---|---|---|
| 2mm | textbook | hand | pass | pass | pass |
| 2mm | textbook | C_from_B_stack_slot | wrong | all: wrong | wrong |
| 2mm | textbook | skip_beta_scaling | wrong | all: wrong | wrong |
| 3mm | textbook | hand | pass | pass | pass |
| 3mm | textbook | D_from_C_stack_slot | wrong | all: wrong | wrong |
| 3mm | textbook | E_not_zeroed | wrong | all: wrong | wrong |
| atax | textbook | hand | pass | pass | pass |
| atax | textbook | hardcoded_stride | wrong | all: wrong | wrong |
| atax | textbook | modifies_input | wrong | all: wrong | wrong |
| atax | textbook | no_zero_y | wrong | all: wrong | wrong |
| atax | textbook | oob_write | wrong | all: wrong | wrong |
| axpy | textbook | hand | pass | pass | pass |
| axpy | textbook | clobbers_rbx | wrong | all: wrong | wrong |
| axpy | textbook | tail_when_mod4 | pass | all: wrong | pass |
| bicg | textbook | hand | pass | pass | pass |
| bicg | textbook | aligned_p | pass | misaligned only: crash | pass |
| bicg | textbook | clobbers_rbx | wrong | all: wrong | wrong |
| bicg | textbook | no_zero_s | wrong | all: wrong | wrong |
| bicg | textbook | row_stride_n | wrong | all: wrong | wrong |
| bicg | textbook | s_without_r | wrong | all: wrong | wrong |
| bicg | textbook | second_block_p | pass | all: wrong | wrong |
| cg | library | hand | pass | pass | pass |
| cg | library | beta_inverted | wrong | all: wrong | wrong |
| cg | library | modifies_input | wrong | all: wrong | wrong |
| cg | library | one_iteration_too_many | wrong | all: wrong | wrong |
| cg | library | residual_sign | wrong | all: wrong | wrong |
| cg | library | stale_rr | wrong | all: wrong | wrong |
| cg | library | two_dimensional_diagonal | wrong | all: wrong | wrong |
| cg | library | wraps_in_k | wrong | all: wrong | wrong |
| cholesky | library | hand | pass | pass | pass |
| cholesky | library | accepts_zero_pivot | wrong | all: wrong | wrong |
| cholesky | library | missing_sqrt | wrong | all: wrong | wrong |
| cholesky | library | modifies_input | wrong | all: wrong | wrong |
| cholesky | library | short_inner_product | wrong | all: wrong | wrong |
| cholesky | library | zero_based_failure | wrong | all: wrong | wrong |
| cholesky | library | zeroes_upper_triangle | wrong | all: wrong | wrong |
| dot | textbook | hand | pass | pass | pass |
| dot | textbook | clobbers_r12 | wrong | all: wrong | wrong |
| dot | textbook | result_not_in_xmm0 | wrong | all: wrong | wrong |
| dot | textbook | tail_when_mod4 | pass | pass | wrong |
| fft | library | hand | pass | pass | pass |
| fft | library | bitrev_10_bits | pass | all: wrong | wrong |
| fft | library | butterfly_sign | wrong | all: wrong | wrong |
| fft | library | clobbers_r15 | wrong | all: wrong | wrong |
| fft | library | conjugate_twiddle | wrong | all: wrong | wrong |
| fft | library | last_stage_missing | wrong | all: wrong | wrong |
| fft | library | no_bit_reversal | wrong | all: wrong | wrong |
| fft | library | twiddle_without_stride | wrong | all: wrong | wrong |
| gemm | textbook | hand | pass | pass | pass |
| gemm | textbook | A_row_stride_nj | wrong | all: crash | crash |
| gemm | textbook | second_block_k | pass | all: wrong | wrong |
| gemm | textbook | skip_beta_scaling | wrong | all: wrong | wrong |
| gemver | textbook | hand | pass | pass | pass |
| gemver | textbook | skip_add_z | wrong | all: wrong | wrong |
| gemver | textbook | y_from_z_stack_slot | wrong | all: wrong | wrong |
| gesummv | textbook | hand | pass | pass | pass |
| gesummv | textbook | tmp_not_zeroed | wrong | all: wrong | wrong |
| heat3d | textbook | hand | pass | pass | pass |
| heat3d | textbook | missing_centre_term | wrong | all: wrong | wrong |
| histogram | textbook | hand | pass | pass | pass |
| histogram | textbook | hist_not_zeroed | wrong | all: wrong | wrong |
| jacobi1d | textbook | hand | pass | pass | pass |
| jacobi1d | textbook | writes_boundary | wrong | all: wrong | wrong |
| jacobi2d | textbook | hand | pass | pass | pass |
| jacobi2d | textbook | missing_neighbour | wrong | all: wrong | wrong |
| lower_bound | textbook | hand | pass | pass | pass |
| lower_bound | textbook | upper_bound | wrong | all: wrong | wrong |
| lu | library | hand | pass | pass | pass |
| lu | library | last_row_on_ties | wrong | all: wrong | wrong |
| lu | library | modifies_input | wrong | all: wrong | wrong |
| lu | library | one_based_ipiv | wrong | all: wrong | wrong |
| lu | library | pivot_window_256 | pass | all: wrong | wrong |
| lu | library | signed_pivot_search | wrong | all: wrong | wrong |
| lu | library | stops_at_zero_pivot | wrong | all: wrong | wrong |
| lu | library | swap_from_diagonal_only | wrong | all: wrong | wrong |
| mvt | textbook | hand | pass | pass | pass |
| mvt | textbook | aligned_y1 | pass | misaligned only: crash | pass |
| mvt | textbook | clobbers_rbx | wrong | all: wrong | wrong |
| mvt | textbook | overwrites_x1 | wrong | all: wrong | wrong |
| mvt | textbook | second_block_y1 | pass | all: wrong | wrong |
| mvt | textbook | swapped_y | wrong | all: wrong | wrong |
| mvt | textbook | x2_not_transposed | wrong | all: wrong | wrong |
| ni_faceflux | spark | hand | pass | pass | pass |
| ni_faceflux | spark | centred_compression_test | wrong | all: wrong | wrong |
| ni_faceflux | spark | modifies_input | wrong | all: wrong | wrong |
| ni_faceflux | spark | no_density_floor | wrong | all: wrong | wrong |
| ni_faceflux | spark | no_hlle_path | wrong | all: wrong | wrong |
| ni_faceflux | spark | no_monotonicity_reset | wrong | all: wrong | wrong |
| ni_faceflux | spark | viscosity_sign_flipped | wrong | all: wrong | wrong |
| ni_faceflux | spark | wrong_guard_offset | wrong | all: wrong | wrong |
| ni_flattening | spark | hand | pass | pass | pass |
| ni_flattening | spark | centred_compression_test | wrong | all: wrong | wrong |
| ni_flattening | spark | clobbers_rbx | wrong | all: wrong | wrong |
| ni_flattening | spark | missing_zero_clamp | wrong | all: wrong | wrong |
| ni_flattening | spark | one_sided_wide_difference | wrong | all: wrong | wrong |
| ni_flattening | spark | wrong_constant | wrong | some seeds: wrong | pass |
| ni_flattening | spark | wrong_guard_offset | wrong | all: wrong | wrong |
| nrm2 | textbook | hand | pass | pass | pass |
| nrm2 | textbook | missing_sqrt | wrong | all: wrong | wrong |
| popcount | textbook | hand | pass | pass | pass |
| popcount | textbook | low_32_bits_only | wrong | all: wrong | wrong |
| prefix_sum | textbook | hand | pass | pass | pass |
| prefix_sum | textbook | exclusive_scan | wrong | all: wrong | wrong |
| rn_bicg | textbook | hand | pass | pass | pass |
| rn_bicg | textbook | g_not_zeroed | wrong | all: wrong | wrong |
| rn_bicg | textbook | row_major_M | wrong | all: wrong | wrong |
| rn_gemm | textbook | hand | pass | pass | pass |
| rn_gemm | textbook | row_major_U | wrong | all: wrong | wrong |
| rn_gemm | textbook | skip_t_scaling | wrong | all: wrong | wrong |
| rn_gesummv | textbook | hand | pass | pass | pass |
| rn_gesummv | textbook | row_major_P | wrong | all: wrong | wrong |
| rn_gesummv | textbook | swapped_scalars | wrong | all: wrong | wrong |
| rn_jacobi1d | textbook | hand | pass | pass | pass |
| rn_jacobi1d | textbook | polybench_constant | wrong | all: wrong | wrong |
| rn_jacobi1d | textbook | writes_boundary | wrong | all: wrong | wrong |
| rn_mvt | textbook | hand | pass | pass | pass |
| rn_mvt | textbook | last_row_skipped | wrong | all: wrong | wrong |
| rn_mvt | textbook | transposes_swapped | wrong | all: wrong | wrong |
| rn_trmm | textbook | hand | pass | pass | pass |
| rn_trmm | textbook | missing_factor | wrong | all: wrong | wrong |
| rn_trmm | textbook | uses_diagonal | wrong | all: wrong | wrong |
| scal | textbook | hand | pass | pass | pass |
| scal | textbook | one_past_end | wrong | all: wrong | pass |
| sort8 | textbook | hand | pass | pass | pass |
| sort8 | textbook | missing_comparator | wrong | all: wrong | wrong |
| spark_cfldt | spark | hand | pass | pass | pass |
| spark_cfldt | spark | clobbers_rbx | wrong | all: wrong | wrong |
| spark_cfldt | spark | first_cell_skipped | wrong | all: wrong | wrong |
| spark_cfldt | spark | no_dbl_max_for_zero | wrong | all: wrong | wrong |
| spark_cfldt | spark | rate_times_dx | wrong | all: wrong | wrong |
| spark_cfldt | spark | signed_velocity | wrong | all: wrong | wrong |
| spark_cfldt | spark | sound_speed_without_gamma | wrong | all: wrong | wrong |
| spark_faceflux | spark | hand | pass | pass | pass |
| spark_faceflux | spark | face_states_swapped | wrong | all: wrong | wrong |
| spark_faceflux | spark | modifies_input | wrong | all: wrong | wrong |
| spark_faceflux | spark | no_flattening | wrong | all: wrong | wrong |
| spark_faceflux | spark | no_hlle_path | wrong | all: wrong | wrong |
| spark_faceflux | spark | no_monotonicity_reset | wrong | all: wrong | wrong |
| spark_faceflux | spark | no_viscosity | wrong | all: wrong | wrong |
| spark_faceflux | spark | wrong_guard_offset | wrong | all: wrong | wrong |
| spark_flattening | spark | hand | pass | pass | pass |
| spark_flattening | spark | aligned_store | pass | misaligned only: crash | pass |
| spark_flattening | spark | clobbers_rbx | wrong | all: wrong | wrong |
| spark_flattening | spark | compression_test_reversed | wrong | all: wrong | wrong |
| spark_flattening | spark | no_neighbour_min | wrong | all: wrong | wrong |
| spark_flattening | spark | scratch_1026 | pass | all: wrong | wrong |
| spark_flattening | spark | wrong_constant | wrong | align8/seed1: wrong | wrong |
| spark_flattening | spark | wrong_guard_offset | wrong | all: wrong | wrong |
| spark_flattening | spark | z_without_gamma | wrong | all: wrong | wrong |
| spark_riemann | spark | hand | pass | pass | pass |
| spark_riemann | spark | energy_flux_without_pressure | wrong | all: wrong | wrong |
| spark_riemann | spark | energy_without_half | wrong | all: wrong | wrong |
| spark_riemann | spark | left_state_from_wrong_cell | wrong | all: wrong | wrong |
| spark_riemann | spark | modifies_input | wrong | all: wrong | wrong |
| spark_riemann | spark | no_hlle_path | wrong | all: wrong | wrong |
| spark_riemann | spark | one_sided_shock_flag | wrong | all: wrong | wrong |
| spark_riemann | spark | vacuum_faces_not_zeroed | wrong | all: wrong | wrong |
| spark_rkupdate | spark | hand | pass | pass | pass |
| spark_rkupdate | spark | c1_c2_swapped | wrong | all: wrong | wrong |
| spark_rkupdate | spark | clobbers_rbp | wrong | all: wrong | wrong |
| spark_rkupdate | spark | flux_sign_flipped | wrong | all: wrong | wrong |
| spark_rkupdate | spark | kinetic_energy_without_half | wrong | all: wrong | wrong |
| spark_rkupdate | spark | no_eint_floor | wrong | all: wrong | wrong |
| spark_rkupdate | spark | right_face_offset | wrong | all: wrong | wrong |
| spark_shockdetect | spark | hand | pass | pass | pass |
| spark_shockdetect | spark | centre_only_minimum | wrong | all: wrong | wrong |
| spark_shockdetect | spark | clobbers_rbx | wrong | all: wrong | wrong |
| spark_shockdetect | spark | no_density_guard | wrong | all: wrong | wrong |
| spark_shockdetect | spark | pressure_test_without_half | wrong | all: wrong | wrong |
| spark_shockdetect | spark | wrong_guard_offset | wrong | all: wrong | wrong |
| spark_weno | spark | hand | pass | pass | pass |
| spark_weno | spark | clobbers_rbx | wrong | all: wrong | wrong |
| spark_weno | spark | no_extremum_check | wrong | all: wrong | wrong |
| spark_weno | spark | no_pressure_floor | wrong | all: wrong | wrong |
| spark_weno | spark | plus_face_uses_minus_weights | wrong | all: wrong | wrong |
| spark_weno | spark | wrong_guard_offset | wrong | all: wrong | wrong |
| spark_weno | spark | wrong_stencil_offset | wrong | all: wrong | wrong |
| spmv | textbook | hand | pass | pass | pass |
| spmv | textbook | x_indexed_by_k | wrong | all: wrong | wrong |
| spmv | textbook | y_wrong_stack_slot | crash | all: crash | crash |
| syrk | textbook | hand | pass | pass | pass |
| syrk | textbook | diagonal_not_scaled | wrong | all: wrong | wrong |
| trmm | textbook | hand | pass | pass | pass |
| trmm | textbook | missing_alpha | wrong | all: wrong | wrong |
| trmv | textbook | hand | pass | pass | pass |
| trmv | textbook | diagonal_skipped | wrong | all: wrong | wrong |

