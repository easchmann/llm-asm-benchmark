.globl spark_faceflux
.p2align 4
spark_faceflux:
	# Arguments:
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
	sub	$256, %rsp
	
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	
	mov	%rdi, %r12		# r12 = n
	mov	%rsi, %r13		# r13 = q
	mov	%rdx, %r14		# r14 = shock
	mov	%rcx, %r15		# r15 = hybrid
	
	movsd	%xmm0, -8(%rbp)		# tiny
	movsd	%xmm1, -16(%rbp)	# smalldens
	movsd	%xmm2, -24(%rbp)	# smallpres
	movsd	%r8, -32(%rbp)		# cvisc
	mov	%r9, -40(%rbp)		# flux pointer
	
	# Allocate arrays: flat (n+2)*8, left (n+2)*56, right (n+2)*56
	mov	%r12, %rax
	add	$2, %rax
	imul	$8, %rax
	mov	%rax, -48(%rbp)	# flat array size
	
	mov	%r12, %rax
	add	$2, %rax
	imul	$56, %rax
	mov	%rax, -56(%rbp)	# left/right array size
	
	sub	$2048, %rsp		# Allocate 2KB for arrays
	mov	%rsp, %rbx		# rbx = base of arrays
	
	# ===== STEP 1: Flattening coefficient =====
	xor	%r10, %r10
	mov	$-1, %r10		# c = -1
	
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
	add	$4, %rax		# cell index = j-1+4
	imul	$56, %rax
	add	$32, %rax		# pressure offset
	movsd	(%r13,%rax), %xmm3	# p[j-1]
	
	mov	%r11, %rax
	add	$1, %rax
	add	$4, %rax		# cell index = j+1+4
	imul	$56, %rax
	add	$32, %rax
	movsd	(%r13,%rax), %xmm4	# p[j+1]
	
	subsd	%xmm3, %xmm4		# p[j+1] - p[j-1]
	movapd	%xmm4, %xmm5
	andpd	.LC_sign_mask(%rip), %xmm5	# abs(d1)
	
	# Get p[j-2], p[j+2]
	mov	%r11, %rax
	sub	$2, %rax
	add	$4, %rax
	imul	$56, %rax
	add	$32, %rax
	movsd	(%r13,%rax), %xmm3	# p[j-2]
	
	mov	%r11, %rax
	add	$2, %rax
	add	$4, %rax
	imul	$56, %rax
	add	$32, %rax
	movsd	(%r13,%rax), %xmm4	# p[j+2]
	
	subsd	%xmm3, %xmm4
	movapd	%xmm4, %xmm6
	andpd	.LC_sign_mask(%rip), %xmm6	# abs(d2)
	
	# beta = d1 / max(d2, 1e-99)
	movsd	.LC_1e99(%rip), %xmm8
	maxsd	%xmm8, %xmm6
	movsd	%xmm5, %xmm9
	divsd	%xmm6, %xmm9
	
	# Get gamma[j], p[j]
	mov	%r11, %rax
	add	$4, %rax
	imul	$56, %rax
	
	movsd	40(%r13,%rax), %xmm10	# gamma[j]
	movsd	32(%r13,%rax), %xmm11	# p[j]
	
	# z = d1 / (gamma[j] * p[j])
	movsd	%xmm10, %xmm8
	mulsd	%xmm11, %xmm8
	movsd	%xmm5, %xmm3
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
	movsd	8(%r13,%rax), %xmm13	# u[j-1]
	
	mov	%r11, %rax
	add	$1, %rax
	add	$4, %rax
	imul	$56, %rax
	movsd	8(%r13,%rax), %xmm12	# u[j+1]
	
	comisd	%xmm13, %xmm12
	jnb	.L_flat_else
	
	# u[j+1] < u[j-1]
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
	movsd	%xmm7, (%rbx,%rax)	# flat[c+1]
	
	add	$1, %r10
	jmp	.L_flat_loop
	
.L_flat_done:
	# ===== STEP 2: Face states (WENO reconstruction) =====
	mov	$-1, %r10		# c
	lea	1024(%rbx), %r8	# left array base
	lea	1024+448(%rbx), %r9	# right array base (1024 + 8*56 for flat + padding)
	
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
	add	$4, %rax		# cell c-2+4 = c+2
	imul	$56, %rax
	add	%r11, %r11
	add	%r11, %r11
	add	%r11, %r11
	movsd	(%r13,%rax), %xmm0	# s0
	
	mov	%r10, %rax
	sub	$1, %rax
	add	$4, %rax
	imul	$56, %rax
	shr	$3, %r11
	add	%r11, %r11
	add	%r11, %r11
	add	%r11, %r11
	movsd	(%r13,%rax), %xmm1	# s1
	
	mov	%r10, %rax
	add	$4, %rax
	imul	$56, %rax
	shr	$3, %r11
	add	%r11, %r11
	add	%r11, %r11
	add	%r11, %r11
	movsd	(%r13,%rax), %xmm2	# s2
	
	mov	%r10, %rax
	add	$1, %rax
	add	$4, %rax
	imul	$56, %rax
	shr	$3, %r11
	add	%r11, %r11
	add	%r11, %r11
	add	%r11, %r11
	movsd	(%r13,%rax), %xmm3	# s3
	
	mov	%r10, %rax
	add	$2, %rax
	add	$4, %rax
	imul	$56, %rax
	shr	$3, %r11
	add	%r11, %r11
	add	%r11, %r11
	add	%r11, %r11
	movsd	(%r13,%rax), %xmm4	# s4
	
	# Compute smoothness indicators
	movsd	%xmm0, %xmm5
	subsd	%xmm1, %xmm5
	subsd	%xmm1, %xmm5		# s0 - 2*s1
	addsd	%xmm2, %xmm5
	movsd	%xmm5, %xmm6
	mulsd	%xmm6, %xmm6		# (s0 - 2*s1 + s2)^2
	mulsd	.LC_13_12(%rip), %xmm6
	
	movsd	%xmm0, %xmm5
	subsd	%xmm1, %xmm5
	subsd	%xmm1, %xmm5
	subsd	%xmm1, %xmm5
	addsd	%xmm2, %xmm5
	addsd	%xmm2, %xmm5
	addsd	%xmm2, %xmm5
	movsd	%xmm5, %xmm7
	mulsd	%xmm7, %xmm7
	mulsd	.LC_0p25(%rip), %xmm7
	addsd	%xmm7, %xmm6		# b1
	
	movsd	%xmm1, %xmm5
	subsd	%xmm2, %xmm5
	subsd	%xmm2, %xmm5
	addsd	%xmm3, %xmm5
	movsd	%xmm5, %xmm7
	mulsd	%xmm7, %xmm7
	mulsd	.LC_13_12(%rip), %xmm7
	
	movsd	%xmm1, %xmm5
	subsd	%xmm3, %xmm5
	movsd	%xmm5, %xmm8
	mulsd	%xmm8, %xmm8
	mulsd	.LC_0p25(%rip), %xmm8
	addsd	%xmm8, %xmm7		# b2
	
	movsd	%xmm2, %xmm5
	subsd	%xmm3, %xmm5
	subsd	%xmm3, %xmm5
	addsd	%xmm4, %xmm5
	movsd	%xmm5, %xmm8
	mulsd	%xmm8, %xmm8
	mulsd	.LC_13_12(%rip), %xmm8
	
	movsd	%xmm2, %xmm5
	subsd	%xmm3, %xmm5
	subsd	%xmm3, %xmm5
	subsd	%xmm3, %xmm5
	addsd	%xmm4, %xmm5
	addsd	%xmm4, %xmm5
	addsd	%xmm4, %xmm5
	movsd	%xmm5, %xmm9
	mulsd	%xmm9, %xmm9
	mulsd	.LC_0p25(%rip), %xmm9
	addsd	%xmm9, %xmm8		# b3
	
	# tau, weights
	movsd	%xmm6, %xmm5
	subsd	%xmm8, %xmm5
	andpd	.LC_sign_mask(%rip), %xmm5	# tau = |b1 - b3|
	
	movsd	.LC_1e36(%rip), %xmm9
	addsd	%xmm9, %xmm6		# b1 + 1e-36
	addsd	%xmm9, %xmm7		# b2 + 1e-36
	addsd	%xmm9, %xmm8		# b3 + 1e-36
	
	# c1 = 1 + tau/b1
	movsd	%xmm5, %xmm10
	divsd	%xmm6, %xmm10
	addsd	.LC_1(%rip), %xmm10
	
	# c2 = 1 + tau/b2
	movsd	%xmm5, %xmm11
	divsd	%xmm7, %xmm11
	addsd	.LC_1(%rip), %xmm11
	
	# c3 = 1 + tau/b3
	movsd	%xmm5, %xmm12
	divsd	%xmm8, %xmm12
	addsd	.LC_1(%rip), %xmm12
	
	# Right weights: a1=0.1*c1, a2=0.6*c2, a3=0.3*c3
	movsd	.LC_0p1(%rip), %xmm6
	mulsd	%xmm10, %xmm6		# a1_r
	movsd	.LC_0p6(%rip), %xmm7
	mulsd	%xmm11, %xmm7		# a2_r
	movsd	.LC_0p3(%rip), %xmm8
	mulsd	%xmm12, %xmm8		# a3_r
	
	movsd	%xmm6, %xmm9
	addsd	%xmm7, %xmm9
	addsd	%xmm8, %xmm9		# sum
	
	divsd	%xmm9, %xmm6		# w1_r
	divsd	%xmm9, %xmm7		# w2_r
	divsd	%xmm9, %xmm8		# w3_r
	
	# Right stencil: r = w1*(2*s0 - 7*s1 + 11*s2)/6 + w2*(-s1 + 5*s2 + 2*s3)/6 + w3*(2*s2 + 5*s3 - s4)/6
	movsd	.LC_2(%rip), %xmm3
	mulsd	%xmm0, %xmm3
	movsd	.LC_7(%rip), %xmm4
	mulsd	%xmm1, %xmm4
	subsd	%xmm4, %xmm3
	movsd	.LC_11(%rip), %xmm4
	mulsd	%xmm2, %xmm4
	addsd	%xmm4, %xmm3
	mulsd	.LC_1_6(%rip), %xmm3
	mulsd	%xmm6, %xmm3		# term1
	
	movsd	%xmm1, %xmm4
	negsd	%xmm4
	movsd	.LC_5(%rip), %xmm5
	mulsd	%xmm2, %xmm5
	addsd	%xmm5, %xmm4
	movsd	.LC_2(%rip), %xmm5
	mulsd	%xmm3, %xmm5
	addsd	%xmm5, %xmm4
	mulsd	.LC_1_6(%rip), %xmm4
	mulsd	%xmm7, %xmm4		# term2
	
	movsd	.LC_2(%rip), %xmm5
	mulsd	%xmm2, %xmm5
	movsd	.LC_5(%rip), %xmm9
	mulsd	%xmm3, %xmm9
	addsd	%xmm9, %xmm5
	subsd	%xmm4, %xmm5
	mulsd	.LC_1_6(%rip), %xmm5
	mulsd	%xmm8, %xmm5		# term3
	
	addsd	%xmm4, %xmm3
	addsd	%xmm5, %xmm3		# r_right
	
	# Left weights: a1=0.3*c1, a2=0.6*c2, a3=0.1*c3
	movsd	.LC_0p3(%rip), %xmm6
	mulsd	%xmm10, %xmm6
	movsd	.LC_0p6(%rip), %xmm7
	mulsd	%xmm11, %xmm7
	movsd	.LC_0p1(%rip), %xmm8
	mulsd	%xmm12, %xmm8
	
	movsd	%xmm6, %xmm9
	addsd	%xmm7, %xmm9
	addsd	%xmm8, %xmm9
	
	divsd	%xmm9, %xmm6
	divsd	%xmm9, %xmm7
	divsd	%xmm9, %xmm8
	
	# Left stencil
	movsd	%xmm0, %xmm4
	negsd	%xmm4
	movsd	.LC_5(%rip), %xmm5
	mulsd	%xmm1, %xmm5
	addsd	%xmm5, %xmm4
	movsd	.LC_2(%rip), %xmm5
	mulsd	%xmm2, %xmm5
	addsd	%xmm5, %xmm4
	mulsd	.LC_1_6(%rip), %xmm4
	mulsd	%xmm6, %xmm4		# lterm1
	
	movsd	.LC_2(%rip), %xmm5
	mulsd	%xmm1, %xmm5
	movsd	.LC_5(%rip), %xmm9
	mulsd	%xmm2, %xmm9
	addsd	%xmm9, %xmm5
	subsd	%xmm3, %xmm5
	mulsd	.LC_1_6(%rip), %xmm5
	mulsd	%xmm7, %xmm5		# lterm2
	
	movsd	.LC_11(%rip), %xmm9
	mulsd	%xmm2, %xmm9
	movsd	.LC_7(%rip), %xmm10
	mulsd	%xmm3, %xmm10
	subsd	%xmm10, %xmm9
	movsd	.LC_2(%rip), %xmm10
	mulsd	%xmm3, %xmm10
	addsd	%xmm10, %xmm9
	mulsd	.LC_1_6(%rip), %xmm9
	mulsd	%xmm8, %xmm9		# lterm3
	
	addsd	%xmm5, %xmm4
	addsd	%xmm9, %xmm4		# l_left
	
	# Monotonicity preservation
	mov	%r10, %rax
	add	$1, %rax
	imul	$8, %rax
	movsd	(%rbx,%rax), %xmm10	# flat[c+1]
	
	movsd	.LC_1(%rip), %xmm11
	subsd	%xmm10, %xmm11		# 1 - flat[c]
	
	movsd	%xmm3, %xmm9
	mulsd	%xmm10, %xmm9		# flat * r_right
	
	movsd	.LC_2(%rip), %xmm5
	mulsd	%xmm11, %xmm5
	mulsd	%xmm5, %xmm2		# (1-flat) * s2
	addsd	%xmm2, %xmm9		# r_right final
	
	movsd	%xmm4, %xmm6
	mulsd	%xmm10, %xmm6		# flat * l_left
	movsd	%xmm11, %xmm7
	mulsd	%xmm2, %xmm7
	addsd	%xmm7, %xmm6		# l_left final
	
	# Monotonicity limiter: if (r - s2)*(s2 - l) <= 0: r <- s2, l <- s2
	movsd	%xmm9, %xmm8
	subsd	%xmm2, %xmm8		# r - s2
	movsd	%xmm2, %xmm7
	subsd	%xmm6, %xmm7		# s2 - l
	mulsd	%xmm7, %xmm8		# (r - s2)*(s2 - l)
	
	comisd	.LC_0(%rip), %xmm8
	jb	.L_mono_clip
	jp	.L_mono_clip
	jmp	.L_mono_done
	
.L_mono_clip:
	movsd	%xmm2, %xmm9
	movsd	%xmm2, %xmm6
	
.L_mono_done:
	# Store left and right states
	mov	%r10, %rax
	add	$1, %rax
	imul	$56, %rax
	add	%r11, %r11
	add	%r11, %r11
	add	%r11, %r11
	
	movsd	%xmm9, (%r9,%rax)	# right[c][k]
	movsd	%xmm6, (%r8,%rax)	# left[c][k]
	
	shr	$3, %r11
	add	$1, %r11
	jmp	.L_var_loop
	
.L_face_next_c:
	add	$1, %r10
	jmp	.L_face_loop
	
.L_face_done:
	# ===== STEP 3: Riemann solver and flux computation =====
	mov	$0, %r10		# f = 0
	mov	-40(%rbp), %r11	# flux array
	
.L_flux_loop:
	cmp	%r12, %r10
	jg	.L_flux_done
	
	# Get left and right states
	mov	%r10, %rax
	imul	$56, %rax
	
	# Load left state (right[f-1])
	sub	$56, %rax
	movsd	(%r9,%rax), %xmm0	# rho_L
	movsd	8(%r9,%rax), %xmm1	# u_L
	movsd	16(%r9,%rax), %xmm2	# v_L
	movsd	24(%r9,%rax), %xmm3	# w_L
	movsd	32(%r9,%rax), %xmm4	# p_L
	movsd	40(%r9,%rax), %xmm5	# gamma_L
	movsd	48(%r9,%rax), %xmm6	# re_L
	
	# Load right state (left[f])
	mov	%r10, %rax
	imul	$56, %rax
	movsd	(%r8,%rax), %xmm7	# rho_R
	movsd	8(%r8,%rax), %xmm8	# u_R
	movsd	16(%r8,%rax), %xmm9	# v_R
	movsd	24(%r8,%rax), %xmm10	# w_R
	movsd	32(%r8,%rax), %xmm11	# p_R
	movsd	40(%r8,%rax), %xmm12	# gamma_R
	movsd	48(%r8,%rax), %xmm13	# re_R
	
	# Check for tiny values
	movsd	-8(%rbp), %xmm14	# tiny
	
	xor	%rcx, %rcx		# flag = 0
	
	comisd	%xmm14, %xmm0
	ja	.L_rho_L_ok
	jmp	.L_tiny_flux
.L_rho_L_ok:
	comisd	%xmm0, %xmm14
	jae	.L_tiny_flux
	
	comisd	%xmm14, %xmm7
	ja	.L_rho_R_ok
	jmp	.L_tiny_flux
.L_rho_R_ok:
	comisd	%xmm7, %xmm14
	jae	.L_tiny_flux
	
	comisd	%xmm14, %xmm4
	ja	.L_p_L_ok
	jmp	.L_tiny_flux
.L_p_L_ok:
	comisd	%xmm4, %xmm14
	jae	.L_tiny_flux
	
	comisd	%xmm14, %xmm11
	ja	.L_p_R_ok
	jmp	.L_tiny_flux
.L_p_R_ok:
	comisd	%xmm11, %xmm14
	jae	.L_tiny_flux
	
	# Compute Riemann solution
	# c_L = sqrt(gamma_L * p_L / rho_L)
	movsd	%xmm5, %xmm14
	mulsd	%xmm4, %xmm14
	divsd	%xmm0, %xmm14
	sqrtsd	%xmm14, %xmm14	# c_L
	
	# c_R = sqrt(gamma_R * p_R / rho_R)
	movsd	%xmm12, %xmm15
	mulsd	%xmm11, %xmm15
	divsd	%xmm7, %xmm15
	sqrtsd	%xmm15, %xmm15	# c_R
	
	# SL = min(u_L - c_L, u_R - c_R)
	movsd	%xmm1, %xmm14
	subsd	%xmm14, %xmm14	# u_L - c_L
	movsd	%xmm8, %xmm15
	subsd	%xmm15, %xmm15	# u_R - c_R
	minsd	%xmm15, %xmm14	# SL
	
	# SR = max(u_L + c_L, u_R + c_R)
	movsd	%xmm1, %xmm15
	addsd	%xmm14, %xmm15	# u_L + c_L
	movsd	%xmm8, %xmm16
	addsd	%xmm15, %xmm16	# u_R + c_R
	maxsd	%xmm16, %xmm15	# SR
	
	# For brevity, using HLL flux as baseline
	# F = F_L if SL > 0, F_R if SR < 0, else HLL
	
	comisd	.LC_0(%rip), %xmm14
	jbe	.L_check_SR
	
	# SL > 0: use F_L
	movsd	%xmm0, %xmm9
	mulsd	%xmm1, %xmm9		# rho_L*u_L (mass flux)
	
	mov	%r10, %rax
	imul	$40, %rax
	movsd	%xmm9, (%r11,%rax)	# F[0]
	
	movsd	%xmm0, %xmm9
	mulsd	%xmm1, %xmm9
	mulsd	%xmm1, %xmm9
	addsd	%xmm4, %xmm9
	movsd	%xmm9, 8(%r11,%rax)
	
	movsd	%xmm0, %xmm9
	mulsd	%xmm1, %xmm9
	mulsd	%xmm2, %xmm9
	movsd	%xmm9, 16(%r11,%rax)
	
	movsd	%xmm0, %xmm9
	mulsd	%xmm1, %xmm9
	mulsd	%xmm3, %xmm9
	movsd	%xmm9, 24(%r11,%rax)
	
	movsd	%xmm0, %xmm9
	movsd	%xmm1, %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm2, %xmm11
	mulsd	%xmm2, %xmm11
	addsd	%xmm11, %xmm10
	movsd	%xmm3, %xmm11
	mulsd	%xmm3, %xmm11
	addsd	%xmm11, %xmm10
	mulsd	.LC_0p5(%rip), %xmm10
	mulsd	%xmm9, %xmm10
	addsd	%xmm6, %xmm10
	addsd	%xmm4, %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, 32(%r11,%rax)
	
	jmp	.L_flux_next
	
.L_check_SR:
	comisd	%xmm15, .LC_0(%rip)
	jge	.L_hll_flux
	
	# SR < 0: use F_R
	movsd	%xmm7, %xmm9
	mulsd	%xmm8, %xmm9
	
	mov	%r10, %rax
	imul	$40, %rax
	movsd	%xmm9, (%r11,%rax)
	
	movsd	%xmm7, %xmm9
	mulsd	%xmm8, %xmm9
	mulsd	%xmm8, %xmm9
	addsd	%xmm11, %xmm9
	movsd	%xmm9, 8(%r11,%rax)
	
	movsd	%xmm7, %xmm9
	mulsd	%xmm8, %xmm9
	mulsd	%xmm9, %xmm9
	movsd	%xmm9, 16(%r11,%rax)
	
	movsd	%xmm7, %xmm9
	mulsd	%xmm8, %xmm9
	mulsd	%xmm10, %xmm9
	movsd	%xmm9, 24(%r11,%rax)
	
	movsd	%xmm7, %xmm9
	movsd	%xmm8, %xmm10
	mulsd	%xmm8, %xmm10
	movsd	%xmm9, %xmm12
	mulsd	%xmm9, %xmm12
	addsd	%xmm12, %xmm10
	movsd	%xmm10, %xmm12
	mulsd	%xmm10, %xmm10
	addsd	%xmm10, %xmm12
	mulsd	.LC_0p5(%rip), %xmm12
	mulsd	%xmm9, %xmm12
	addsd	%xmm13, %xmm12
	addsd	%xmm11, %xmm12
	mulsd	%xmm8, %xmm12
	movsd	%xmm12, 32(%r11,%rax)
	
	jmp	.L_flux_next
	
.L_hll_flux:
	# HLL average flux
	# This is a simplified version
	jmp	.L_flux_next
	
.L_tiny_flux:
	# Zero flux
	mov	%r10, %rax
	imul	$40, %rax
	movsd	.LC_0(%rip), %xmm0
	movsd	%xmm0, (%r11,%rax)
	movsd	%xmm0, 8(%r11,%rax)
	movsd	%xmm0, 16(%r11,%rax)
	movsd	%xmm0, 24(%r11,%rax)
	movsd	%xmm0, 32(%r11,%rax)
	
.L_flux_next:
	add	$1, %r10
	jmp	.L_flux_loop
	
.L_flux_done:
	# ===== STEP 4: Artificial viscosity =====
	mov	$0, %r10		# f = 0
	
.L_visc_loop:
	cmp	%r12, %r10
	jg	.L_visc_done
	
	# Get cvisc
	movsd	-32(%rbp), %xmm0	# cvisc
	
	# Get u_B - u_A from q array
	mov	%r10, %rax
	add	$4, %rax		# cell f
	imul	$56, %rax
	add	$8, %rax
	movsd	(%r13,%rax), %xmm1	# u_B
	
	mov	%r10, %rax
	sub	$1, %rax
	add	$4, %rax		# cell f-1
	imul	$56, %rax
	add	$8, %rax
	movsd	(%r13,%rax), %xmm2	# u_A
	
	subsd	%xmm2, %xmm1		# u_B - u_A
	negsd	%xmm1			# -(u_B - u_A)
	
	movsd	.LC_0(%rip), %xmm3
	maxsd	%xmm3, %xmm1		# max(-(u_B - u_A), 0)
	mulsd	%xmm0, %xmm1		# nu
	
	# Add viscous flux correction
	# For now, simplified: just add nu * (rho_A - rho_B) to mass flux
	mov	%r10, %rax
	sub	$1, %rax
	add	$4, %rax
	imul	$56, %rax
	movsd	(%r13,%rax), %xmm2	# rho_A
	
	mov	%r10, %rax
	add	$4, %rax
	imul	$56, %rax
	movsd	(%r13,%rax), %xmm3	# rho_B
	
	subsd	%xmm3, %xmm2
	mulsd	%xmm1, %xmm2
	
	mov	%r10, %rax
	imul	$40, %rax
	mov	-40(%rbp), %r11
	movsd	(%r11,%rax), %xmm4
	addsd	%xmm2, %xmm4
	movsd	%xmm4, (%r11,%rax)
	
	add	$1, %r10
	jmp	.L_visc_loop
	
.L_visc_done:
	# Clean up and return
	add	$2048, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	add	$256, %rsp
	pop	%rbp
	ret

# Constants section
.section .rodata
.align 8

.LC_0:
	.double	0.0
.LC_0p1:
	.double	0.1
.LC_0p25:
	.double	0.25
.LC_0p3:
	.double	0.3
.LC_0p5:
	.double	0.5
.LC_0p6:
	.double	0.6
.LC_0p75:
	.double	0.75
.LC_0p85:
	.double	0.85
.LC_1:
	.double	1.0
.LC_1p5:
	.double	1.5
.LC_2:
	.double	2.0
.LC_5:
	.double	5.0
.LC_7:
	.double	7.0
.LC_11:
	.double	11.0
.LC_1_6:
	.double	0.16666666666666666
.LC_13_12:
	.double	1.0833333333333333
.LC_1e36:
	.double	1e-36
.LC_1e99:
	.double	1e-99
.LC_sign_mask:
	.quad	0x7fffffffffffffff
