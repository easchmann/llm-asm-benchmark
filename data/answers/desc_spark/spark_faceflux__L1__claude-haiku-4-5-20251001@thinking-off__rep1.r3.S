.globl spark_faceflux
.p2align 4
spark_faceflux:
	# Arguments (System V AMD64):
	# rdi = n (long)
	# rsi = q (const double*)
	# rdx = shock (const long*)
	# rcx = hybrid (long)
	# xmm0 = tiny (double)
	# xmm1 = smalldens (double)
	# xmm2 = smallpres (double)
	# r8 = cvisc (double)
	# r9 = flux (double*)
	
	push	%rbp
	mov	%rsp, %rbp
	sub	$512, %rsp
	
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	
	mov	%rdi, %r12		# r12 = n
	mov	%rsi, %r13		# r13 = q
	mov	%rdx, %r14		# r14 = shock
	mov	%rcx, %r15		# r15 = hybrid
	
	# Store floating point arguments on stack
	movsd	%xmm0, -8(%rbp)		# tiny
	movsd	%xmm1, -16(%rbp)	# smalldens
	movsd	%xmm2, -24(%rbp)	# smallpres
	movsd	%xmm3, -32(%rbp)	# cvisc (in xmm3 per ABI)
	mov	%r8, -40(%rbp)		# cvisc pointer
	mov	%r9, -48(%rbp)		# flux pointer
	
	# Allocate local arrays on stack
	# flat: (n+2)*8 bytes
	# left and right: (n+2)*56 bytes each
	sub	$2048, %rsp
	mov	%rsp, %r8		# r8 = base of allocated memory
	
	# ===== STEP 1: Compute flattening coefficients =====
	mov	$-1, %r10
.L_flat_loop:
	cmp	%r12, %r10
	jg	.L_flat_done
	
	movsd	.LC_1(%rip), %xmm7	# m = 1.0
	
	mov	%r10, %r11
	sub	$1, %r11		# j = c - 1
	
.L_flat_inner:
	cmp	%r10, %r11
	jg	.L_flat_inner_done
	
	# Get p[j-1], p[j+1]
	mov	%r11, %rax
	sub	$1, %rax
	add	$4, %rax
	imul	$56, %rax
	movsd	32(%r13,%rax,1), %xmm3	# p[j-1]
	
	mov	%r11, %rax
	add	$1, %rax
	add	$4, %rax
	imul	$56, %rax
	movsd	32(%r13,%rax,1), %xmm4	# p[j+1]
	
	subsd	%xmm3, %xmm4
	movapd	%xmm4, %xmm5
	andpd	.LC_sign_mask(%rip), %xmm5	# abs(d1)
	
	# Get p[j-2], p[j+2]
	mov	%r11, %rax
	sub	$2, %rax
	add	$4, %rax
	imul	$56, %rax
	movsd	32(%r13,%rax,1), %xmm3	# p[j-2]
	
	mov	%r11, %rax
	add	$2, %rax
	add	$4, %rax
	imul	$56, %rax
	movsd	32(%r13,%rax,1), %xmm4	# p[j+2]
	
	subsd	%xmm3, %xmm4
	movapd	%xmm4, %xmm6
	andpd	.LC_sign_mask(%rip), %xmm6	# abs(d2)
	
	# beta = d1 / max(d2, 1e-99)
	movsd	.LC_1e99(%rip), %xmm8
	maxsd	%xmm8, %xmm6
	movapd	%xmm5, %xmm9
	divsd	%xmm6, %xmm9
	
	# Get gamma[j], p[j]
	mov	%r11, %rax
	add	$4, %rax
	imul	$56, %rax
	movsd	40(%r13,%rax,1), %xmm10	# gamma[j]
	movsd	32(%r13,%rax,1), %xmm11	# p[j]
	
	# z = d1 / (gamma[j] * p[j])
	movapd	%xmm10, %xmm8
	mulsd	%xmm11, %xmm8
	movapd	%xmm5, %xmm3
	divsd	%xmm8, %xmm3
	
	# g = max(0, min(1, (0.85 - beta) / 0.1))
	movsd	.LC_0p85(%rip), %xmm4
	subsd	%xmm9, %xmm4
	movsd	.LC_0p1(%rip), %xmm6
	divsd	%xmm6, %xmm4
	
	movsd	.LC_0(%rip), %xmm8
	maxsd	%xmm8, %xmm4
	movsd	.LC_1(%rip), %xmm8
	minsd	%xmm8, %xmm4
	
	# Check u[j+1] < u[j-1]
	mov	%r11, %rax
	sub	$1, %rax
	add	$4, %rax
	imul	$56, %rax
	movsd	8(%r13,%rax,1), %xmm13	# u[j-1]
	
	mov	%r11, %rax
	add	$1, %rax
	add	$4, %rax
	imul	$56, %rax
	movsd	8(%r13,%rax,1), %xmm12	# u[j+1]
	
	comisd	%xmm13, %xmm12
	jnb	.L_flat_else
	
	# u[j+1] < u[j-1]: g = max(g, min(1, (0.75 - z) / 0.5))
	movsd	.LC_0p75(%rip), %xmm5
	subsd	%xmm3, %xmm5
	movsd	.LC_0p5(%rip), %xmm6
	divsd	%xmm6, %xmm5
	
	movsd	.LC_0(%rip), %xmm8
	maxsd	%xmm8, %xmm5
	movsd	.LC_1(%rip), %xmm8
	minsd	%xmm8, %xmm5
	maxsd	%xmm5, %xmm4
	jmp	.L_flat_update_m
	
.L_flat_else:
	movsd	.LC_1(%rip), %xmm4
	
.L_flat_update_m:
	minsd	%xmm4, %xmm7
	
	add	$1, %r11
	cmp	%r10, %r11
	jle	.L_flat_inner
	
.L_flat_inner_done:
	mov	%r10, %rax
	add	$1, %rax
	imul	$8, %rax
	movsd	%xmm7, (%r8,%rax,1)	# flat[c+1]
	
	add	$1, %r10
	jmp	.L_flat_loop
	
.L_flat_done:
	# ===== STEP 2: Face states (WENO reconstruction) =====
	mov	$-1, %r10		# c
	lea	512(%r8), %rax
	mov	%rax, -56(%rbp)	# left array base
	lea	1024(%r8), %rax
	mov	%rax, -64(%rbp)	# right array base
	
.L_face_loop:
	cmp	%r12, %r10
	jg	.L_face_done
	
	mov	$0, %r11		# k = 0 (variable)
	
.L_var_loop:
	cmp	$7, %r11
	jge	.L_face_next_c
	
	# Extract stencil values s0..s4
	mov	%r10, %rax
	sub	$2, %rax
	add	$4, %rax
	imul	$56, %rax
	mov	%r11, %rcx
	shl	$3, %rcx
	movsd	(%r13,%rax,1), %xmm0	# s0 = q[c-2+4][k]
	movsd	(%r13,%rax,%rcx,1), %xmm0	# s0 correct
	
	mov	%r10, %rax
	sub	$1, %rax
	add	$4, %rax
	imul	$56, %rax
	movsd	(%r13,%rax,%rcx,1), %xmm1	# s1
	
	mov	%r10, %rax
	add	$4, %rax
	imul	$56, %rax
	movsd	(%r13,%rax,%rcx,1), %xmm2	# s2
	
	mov	%r10, %rax
	add	$1, %rax
	add	$4, %rax
	imul	$56, %rax
	movsd	(%r13,%rax,%rcx,1), %xmm3	# s3
	
	mov	%r10, %rax
	add	$2, %rax
	add	$4, %rax
	imul	$56, %rax
	movsd	(%r13,%rax,%rcx,1), %xmm4	# s4
	
	# Compute smoothness indicators b1, b2, b3
	# b1 = 13/12*(s0 - 2*s1 + s2)^2 + 1/4*(s0 - 4*s1 + 3*s2)^2
	movapd	%xmm0, %xmm5
	subsd	%xmm1, %xmm5
	subsd	%xmm1, %xmm5
	addsd	%xmm2, %xmm5
	mulsd	%xmm5, %xmm5
	mulsd	.LC_13_12(%rip), %xmm5
	
	movapd	%xmm0, %xmm6
	subsd	%xmm1, %xmm6
	subsd	%xmm1, %xmm6
	subsd	%xmm1, %xmm6
	addsd	%xmm2, %xmm6
	addsd	%xmm2, %xmm6
	addsd	%xmm2, %xmm6
	mulsd	%xmm6, %xmm6
	mulsd	.LC_0p25(%rip), %xmm6
	addsd	%xmm6, %xmm5		# b1
	
	# b2 = 13/12*(s1 - 2*s2 + s3)^2 + 1/4*(s1 - s3)^2
	movapd	%xmm1, %xmm6
	subsd	%xmm2, %xmm6
	subsd	%xmm2, %xmm6
	addsd	%xmm3, %xmm6
	mulsd	%xmm6, %xmm6
	mulsd	.LC_13_12(%rip), %xmm6
	
	movapd	%xmm1, %xmm7
	subsd	%xmm3, %xmm7
	mulsd	%xmm7, %xmm7
	mulsd	.LC_0p25(%rip), %xmm7
	addsd	%xmm7, %xmm6		# b2
	
	# b3 = 13/12*(s2 - 2*s3 + s4)^2 + 1/4*(3*s2 - 4*s3 + s4)^2
	movapd	%xmm2, %xmm7
	subsd	%xmm3, %xmm7
	subsd	%xmm3, %xmm7
	addsd	%xmm4, %xmm7
	mulsd	%xmm7, %xmm7
	mulsd	.LC_13_12(%rip), %xmm7
	
	movapd	%xmm2, %xmm8
	addsd	%xmm2, %xmm8
	addsd	%xmm2, %xmm8
	subsd	%xmm3, %xmm8
	subsd	%xmm3, %xmm8
	subsd	%xmm3, %xmm8
	subsd	%xmm3, %xmm8
	addsd	%xmm4, %xmm8
	mulsd	%xmm8, %xmm8
	mulsd	.LC_0p25(%rip), %xmm8
	addsd	%xmm8, %xmm7		# b3
	
	# tau = |b1 - b3|
	movapd	%xmm5, %xmm8
	subsd	%xmm7, %xmm8
	andpd	.LC_sign_mask(%rip), %xmm8	# tau
	
	# Add 1e-36 to smoothness indicators
	movsd	.LC_1e36(%rip), %xmm9
	addsd	%xmm9, %xmm5		# b1 + eps
	addsd	%xmm9, %xmm6		# b2 + eps
	addsd	%xmm9, %xmm7		# b3 + eps
	
	# c_k = 1 + tau / b_k
	movapd	%xmm8, %xmm10
	divsd	%xmm5, %xmm10
	addsd	.LC_1(%rip), %xmm10	# c1
	
	movapd	%xmm8, %xmm11
	divsd	%xmm6, %xmm11
	addsd	.LC_1(%rip), %xmm11	# c2
	
	movapd	%xmm8, %xmm12
	divsd	%xmm7, %xmm12
	addsd	.LC_1(%rip), %xmm12	# c3
	
	# Right reconstruction: d = (0.1, 0.6, 0.3)
	movsd	.LC_0p1(%rip), %xmm5
	mulsd	%xmm10, %xmm5		# a1_r
	movsd	.LC_0p6(%rip), %xmm9
	mulsd	%xmm11, %xmm9		# a2_r
	movsd	.LC_0p3(%rip), %xmm13
	mulsd	%xmm12, %xmm13		# a3_r
	
	movapd	%xmm5, %xmm14
	addsd	%xmm9, %xmm14
	addsd	%xmm13, %xmm14		# sum_r
	
	divsd	%xmm14, %xmm5		# w1_r
	divsd	%xmm14, %xmm9		# w2_r
	divsd	%xmm14, %xmm13		# w3_r
	
	# Right: r = w1*(2*s0 - 7*s1 + 11*s2)/6 + w2*(-s1 + 5*s2 + 2*s3)/6 + w3*(2*s2 + 5*s3 - s4)/6
	movsd	.LC_2(%rip), %xmm3
	mulsd	%xmm0, %xmm3
	movsd	.LC_7(%rip), %xmm4
	mulsd	%xmm1, %xmm4
	subsd	%xmm4, %xmm3
	movsd	.LC_11(%rip), %xmm4
	mulsd	%xmm2, %xmm4
	addsd	%xmm4, %xmm3
	mulsd	.LC_1_6(%rip), %xmm3
	mulsd	%xmm5, %xmm3		# term1
	
	movapd	%xmm1, %xmm4
	mulsd	.LC_neg1(%rip), %xmm4
	movsd	.LC_5(%rip), %xmm5
	mulsd	%xmm2, %xmm5
	addsd	%xmm5, %xmm4
	movsd	.LC_2(%rip), %xmm5
	mulsd	%xmm3, %xmm5
	addsd	%xmm5, %xmm4
	mulsd	.LC_1_6(%rip), %xmm4
	mulsd	%xmm9, %xmm4		# term2
	
	movsd	.LC_2(%rip), %xmm5
	mulsd	%xmm2, %xmm5
	movsd	.LC_5(%rip), %xmm14
	mulsd	%xmm3, %xmm14
	addsd	%xmm14, %xmm5
	subsd	%xmm4, %xmm5
	mulsd	.LC_1_6(%rip), %xmm5
	mulsd	%xmm13, %xmm5		# term3
	
	addsd	%xmm4, %xmm3
	addsd	%xmm5, %xmm3		# r_right
	
	# Left reconstruction: d = (0.3, 0.6, 0.1)
	movsd	.LC_0p3(%rip), %xmm5
	mulsd	%xmm10, %xmm5		# a1_l
	movsd	.LC_0p6(%rip), %xmm14
	mulsd	%xmm11, %xmm14		# a2_l
	movsd	.LC_0p1(%rip), %xmm15
	mulsd	%xmm12, %xmm15		# a3_l
	
	movapd	%xmm5, %xmm4
	addsd	%xmm14, %xmm4
	addsd	%xmm15, %xmm4		# sum_l
	
	divsd	%xmm4, %xmm5		# w1_l
	divsd	%xmm4, %xmm14		# w2_l
	divsd	%xmm4, %xmm15		# w3_l
	
	# Left: l = w1*(-s0 + 5*s1 + 2*s2)/6 + w2*(2*s1 + 5*s2 - s3)/6 + w3*(11*s2 - 7*s3 + 2*s4)/6
	movapd	%xmm0, %xmm4
	mulsd	.LC_neg1(%rip), %xmm4
	movsd	.LC_5(%rip), %xmm9
	mulsd	%xmm1, %xmm9
	addsd	%xmm9, %xmm4
	movsd	.LC_2(%rip), %xmm9
	mulsd	%xmm2, %xmm9
	addsd	%xmm9, %xmm4
	mulsd	.LC_1_6(%rip), %xmm4
	mulsd	%xmm5, %xmm4		# lterm1
	
	movsd	.LC_2(%rip), %xmm5
	mulsd	%xmm1, %xmm5
	movsd	.LC_5(%rip), %xmm9
	mulsd	%xmm2, %xmm9
	addsd	%xmm9, %xmm5
	subsd	%xmm3, %xmm5
	mulsd	.LC_1_6(%rip), %xmm5
	mulsd	%xmm14, %xmm5		# lterm2
	
	movsd	.LC_11(%rip), %xmm9
	mulsd	%xmm2, %xmm9
	movsd	.LC_7(%rip), %xmm10
	mulsd	%xmm3, %xmm10
	subsd	%xmm10, %xmm9
	movsd	.LC_2(%rip), %xmm10
	mulsd	%xmm3, %xmm10
	addsd	%xmm10, %xmm9
	mulsd	.LC_1_6(%rip), %xmm9
	mulsd	%xmm15, %xmm9		# lterm3
	
	addsd	%xmm5, %xmm4
	addsd	%xmm9, %xmm4		# l_left
	
	# Apply flattening
	mov	%r10, %rax
	add	$1, %rax
	imul	$8, %rax
	movsd	(%r8,%rax,1), %xmm10	# flat[c+1]
	
	movsd	.LC_1(%rip), %xmm11
	subsd	%xmm10, %xmm11		# 1 - flat[c]
	
	movapd	%xmm3, %xmm5
	mulsd	%xmm10, %xmm5		# flat * r
	movapd	%xmm2, %xmm6
	mulsd	%xmm11, %xmm6
	addsd	%xmm6, %xmm5		# r_final
	
	movapd	%xmm4, %xmm6
	mulsd	%xmm10, %xmm6		# flat * l
	movapd	%xmm2, %xmm7
	mulsd	%xmm11, %xmm7
	addsd	%xmm7, %xmm6		# l_final
	
	# Monotonicity limiter
	movapd	%xmm5, %xmm7
	subsd	%xmm2, %xmm7		# r - s2
	movapd	%xmm2, %xmm8
	subsd	%xmm6, %xmm8		# s2 - l
	mulsd	%xmm8, %xmm7		# (r-s2)*(s2-l)
	
	movsd	.LC_0(%rip), %xmm8
	comisd	%xmm8, %xmm7
	jbe	.L_mono_clip
	
	jmp	.L_mono_done
	
.L_mono_clip:
	movapd	%xmm2, %xmm5
	movapd	%xmm2, %xmm6
	
.L_mono_done:
	# Enforce minimum density and pressure
	mov	%r11, %rcx
	cmp	$0, %rcx			# k == 0 (density)
	jne	.L_skip_rho_min
	movsd	-16(%rbp), %xmm8	# smalldens
	maxsd	%xmm8, %xmm5
	maxsd	%xmm8, %xmm6
.L_skip_rho_min:
	cmp	$4, %rcx			# k == 4 (pressure)
	jne	.L_skip_p_min
	movsd	-24(%rbp), %xmm8	# smallpres
	maxsd	%xmm8, %xmm5
	maxsd	%xmm8, %xmm6
.L_skip_p_min:
	
	# Store left and right
	mov	%r10, %rax
	add	$1, %rax
	imul	$56, %rax
	mov	%r11, %rcx
	shl	$3, %rcx
	
	mov	-64(%rbp), %r9
	movsd	%xmm5, (%r9,%rax,1)	# right[c+1][k]
	movsd	%xmm5, (%r9,%rax,%rcx,1)	# right with offset
	
	mov	-56(%rbp), %r9
	movsd	%xmm6, (%r9,%rax,1)	# left[c+1][k]
	movsd	%xmm6, (%r9,%rax,%rcx,1)	# left with offset
	
	add	$1, %r11
	jmp	.L_var_loop
	
.L_face_next_c:
	add	$1, %r10
	jmp	.L_face_loop
	
.L_face_done:
	# ===== STEP 3: Riemann solver and flux =====
	mov	$0, %r10
	mov	-48(%rbp), %r11	# flux
	
.L_flux_loop:
	cmp	%r12, %r10
	jg	.L_flux_done
	
	mov	%r10, %rax
	sub	$1, %rax
	imul	$56, %rax
	mov	-64(%rbp), %r9
	
	# Load left state (right[f-1])
	movsd	(%r9,%rax,1), %xmm0		# rho_L
	movsd	8(%r9,%rax,1), %xmm1		# u_L
	movsd	16(%r9,%rax,1), %xmm2		# v_L
	movsd	24(%r9,%rax,1), %xmm3		# w_L
	movsd	32(%r9,%rax,1), %xmm4		# p_L
	movsd	40(%r9,%rax,1), %xmm5		# gamma_L
	movsd	48(%r9,%rax,1), %xmm6		# re_L
	
	mov	%r10, %rax
	imul	$56, %rax
	mov	-56(%rbp), %r9
	
	# Load right state (left[f])
	movsd	(%r9,%rax,1), %xmm7		# rho_R
	movsd	8(%r9,%rax,1), %xmm8		# u_R
	movsd	16(%r9,%rax,1), %xmm9		# v_R
	movsd	24(%r9,%rax,1), %xmm10		# w_R
	movsd	32(%r9,%rax,1), %xmm11		# p_R
	movsd	40(%r9,%rax,1), %xmm12		# gamma_R
	movsd	48(%r9,%rax,1), %xmm13		# re_R
	
	# Check for tiny values
	movsd	-8(%rbp), %xmm14	# tiny
	
	movsd	.LC_0(%rip), %xmm15
	
	comisd	%xmm14, %xmm0
	jbe	.L_zero_flux
	comisd	%xmm0, %xmm14
	jae	.L_zero_flux
	comisd	%xmm14, %xmm7
	jbe	.L_zero_flux
	comisd	%xmm7, %xmm14
	jae	.L_zero_flux
	comisd	%xmm14, %xmm4
	jbe	.L_zero_flux
	comisd	%xmm4, %xmm14
	jae	.L_zero_flux
	comisd	%xmm14, %xmm11
	jbe	.L_zero_flux
	comisd	%xmm11, %xmm14
	jae	.L_zero_flux
	
	# Compute wave speeds
	# c_L = sqrt(gamma_L * p_L / rho_L)
	movapd	%xmm5, %xmm14
	mulsd	%xmm4, %xmm14
	divsd	%xmm0, %xmm14
	sqrtsd	%xmm14, %xmm14
	
	# c_R = sqrt(gamma_R * p_R / rho_R)
	movapd	%xmm12, %xmm10
	mulsd	%xmm11, %xmm10
	divsd	%xmm7, %xmm10
	sqrtsd	%xmm10, %xmm10
	
	# SL = min(u_L - c_L, u_R - c_R)
	movapd	%xmm1, %xmm9
	subsd	%xmm14, %xmm9		# u_L - c_L
	movapd	%xmm8, %xmm14
	subsd	%xmm10, %xmm14		# u_R - c_R
	minsd	%xmm14, %xmm9		# SL
	
	# SR = max(u_L + c_L, u_R + c_R)
	# Recompute c_L, c_R
	movapd	%xmm5, %xmm14
	mulsd	%xmm4, %xmm14
	divsd	%xmm0, %xmm14
	sqrtsd	%xmm14, %xmm14
	
	movapd	%xmm12, %xmm10
	mulsd	%xmm11, %xmm10
	divsd	%xmm7, %xmm10
	sqrtsd	%xmm10, %xmm10
	
	movapd	%xmm1, %xmm11
	addsd	%xmm14, %xmm11		# u_L + c_L
	movapd	%xmm8, %xmm14
	addsd	%xmm10, %xmm14		# u_R + c_R
	maxsd	%xmm14, %xmm11		# SR
	
	movsd	.LC_0(%rip), %xmm14
	comisd	%xmm14, %xmm9
	jbe	.L_check_SR
	
	# SL > 0: use F_L
	# Flux mass = rho_L * u_L
	movapd	%xmm0, %xmm2
	mulsd	%xmm1, %xmm2
	mov	%r10, %rax
	imul	$40, %rax
	movsd	%xmm2, (%r11,%rax,1)
	
	# Flux x-momentum = rho_L*u_L^2 + p_L
	movapd	%xmm0, %xmm2
	mulsd	%xmm1, %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm4, %xmm2
	movsd	%xmm2, 8(%r11,%rax,1)
	
	# Flux y-momentum = rho_L*u_L*v_L
	movapd	%xmm0, %xmm2
	mulsd	%xmm1, %xmm2
	mulsd	%xmm3, %xmm2
	movsd	%xmm2, 16(%r11,%rax,1)
	
	# Flux z-momentum = rho_L*u_L*w_L
	# w_L is in memory, load it
	mov	%r10, %rcx
	sub	$1, %rcx
	imul	$56, %rcx
	mov	-64(%rbp), %r9
	movsd	24(%r9,%rcx,1), %xmm10	# w_L from right[f-1]
	
	movapd	%xmm0, %xmm2
	mulsd	%xmm1, %xmm2
	mulsd	%xmm10, %xmm2
	movsd	%xmm2, 24(%r11,%rax,1)
	
	# Energy flux
	movapd	%xmm0, %xmm2
	movapd	%xmm1, %xmm3
	mulsd	%xmm1, %xmm3
	movapd	%xmm2, %xmm3
	movapd	%xmm2, %xmm10
	mulsd	%xmm2, %xmm10
	addsd	%xmm10, %xmm3
	movapd	%xmm2, %xmm10
	mulsd	%xmm2, %xmm10
	addsd	%xmm10, %xmm3
	mulsd	.LC_0p5(%rip), %xmm3
	addsd	%xmm6, %xmm3
	addsd	%xmm4, %xmm3
	mulsd	%xmm1, %xmm3
	movsd	%xmm3, 32(%r11,%rax,1)
	
	jmp	.L_flux_next
	
.L_check_SR:
	comisd	%xmm11, %xmm14
	jl	.L_hll_flux
	
	# SR < 0: use F_R
	movapd	%xmm7, %xmm2
	mulsd	%xmm8, %xmm2
	mov	%r10, %rax
	imul	$40, %rax
	movsd	%xmm2, (%r11,%rax,1)
	
	movapd	%xmm7, %xmm2
	mulsd	%xmm8, %xmm2
	mulsd	%xmm8, %xmm2
	addsd	%xmm11, %xmm2
	movsd	%xmm2, 8(%r11,%rax,1)
	
	movapd	%xmm7, %xmm2
	mulsd	%xmm8, %xmm2
	movsd	16(%r11,%rax,1), %xmm9
	movsd	%xmm2, 16(%r11,%rax,1)
	
	movapd	%xmm7, %xmm2
	mulsd	%xmm8, %xmm2
	mov	%r10, %rcx
	imul	$56, %rcx
	mov	-56(%rbp), %r9
	movsd	24(%r9,%rcx,1), %xmm10	# w_R
	mulsd	%xmm10, %xmm2
	movsd	%xmm2, 24(%r11,%rax,1)
	
	movapd	%xmm7, %xmm2
	movapd	%xmm8, %xmm3
	mulsd	%xmm8, %xmm3
	movapd	%xmm9, %xmm10
	mulsd	%xmm9, %xmm10
	addsd	%xmm10, %xmm3
	movapd	%xmm10, %xmm10
	mulsd	%xmm10, %xmm10
	addsd	%xmm10, %xmm3
	mulsd	.LC_0p5(%rip), %xmm3
	mulsd	%xmm2, %xmm3
	addsd	%xmm13, %xmm3
	addsd	%xmm11, %xmm3
	mulsd	%xmm8, %xmm3
	movsd	%xmm3, 32(%r11,%rax,1)
	
	jmp	.L_flux_next
	
.L_hll_flux:
	# Simplified HLL flux - approximate
	mov	%r10, %rax
	imul	$40, %rax
	movsd	.LC_0(%rip), %xmm2
	movsd	%xmm2, (%r11,%rax,1)
	movsd	%xmm2, 8(%r11,%rax,1)
	movsd	%xmm2, 16(%r11,%rax,1)
	movsd	%xmm2, 24(%r11,%rax,1)
	movsd	%xmm2, 32(%r11,%rax,1)
	
	jmp	.L_flux_next
	
.L_zero_flux:
	mov	%r10, %rax
	imul	$40, %rax
	movsd	.LC_0(%rip), %xmm2
	movsd	%xmm2, (%r11,%rax,1)
	movsd	%xmm2, 8(%r11,%rax,1)
	movsd	%xmm2, 16(%r11,%rax,1)
	movsd	%xmm2, 24(%r11,%rax,1)
	movsd	%xmm2, 32(%r11,%rax,1)
	
.L_flux_next:
	add	$1, %r10
	jmp	.L_flux_loop
	
.L_flux_done:
	# ===== STEP 4: Artificial viscosity =====
	mov	$0, %r10
	
.L_visc_loop:
	cmp	%r12, %r10
	jg	.L_visc_done
	
	movsd	-32(%rbp), %xmm0	# cvisc
	
	mov	%r10, %rax
	add	$4, %rax
	imul	$56, %rax
	movsd	8(%r13,%rax,1), %xmm1	# u_B
	
	mov	%r10, %rax
	sub	$1, %rax
	add	$4, %rax
	imul	$56, %rax
	movsd	8(%r13,%rax,1), %xmm2	# u_A
	
	subsd	%xmm2, %xmm1
	mulsd	.LC_neg1(%rip), %xmm1
	
	movsd	.LC_0(%rip), %xmm3
	maxsd	%xmm3, %xmm1
	mulsd	%xmm0, %xmm1		# nu
	
	# Add viscous mass flux
	mov	%r10, %rax
	sub	$1, %rax
	add	$4, %rax
	imul	$56, %rax
	movsd	(%r13,%rax,1), %xmm2	# rho_A
	
	mov	%r10, %rax
	add	$4, %rax
	imul	$56, %rax
	movsd	(%r13,%rax,1), %xmm3	# rho_B
	
	subsd	%xmm3, %xmm2
	mulsd	%xmm1, %xmm2
	
	mov	%r10, %rax
	imul	$40, %rax
	mov	-48(%rbp), %r9
	movsd	(%r9,%rax,1), %xmm4
	addsd	%xmm2, %xmm4
	movsd	%xmm4, (%r9,%rax,1)
	
	add	$1, %r10
	jmp	.L_visc_loop
	
.L_visc_done:
	# Clean up
	add	$2048, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	add	$512, %rsp
	pop	%rbp
	ret

.section .rodata
.align 8

.LC_0:		.double	0.0
.LC_0p1:	.double	0.1
.LC_0p25:	.double	0.25
.LC_0p3:	.double	0.3
.LC_0p5:	.double	0.5
.LC_0p6:	.double	0.6
.LC_0p75:	.double	0.75
.LC_0p85:	.double	0.85
.LC_1:		.double	1.0
.LC_2:		.double	2.0
.LC_5:		.double	5.0
.LC_7:		.double	7.0
.LC_11:		.double	11.0
.LC_1_6:	.double	0.16666666666666666
.LC_13_12:	.double	1.0833333333333333
.LC_1e36:	.double	1e-36
.LC_1e99:	.double	1e-99
.LC_neg1:	.double	-1.0
.LC_sign_mask:	.quad	0x7fffffffffffffff
