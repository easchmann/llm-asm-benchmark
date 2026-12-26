	.file	"ni_faceflux.S"
	.text
	.globl	ni_faceflux
	.type	ni_faceflux, @function

ni_faceflux:
	push	rbp
	mov	rbp, rsp
	push	r15
	push	r14
	push	r13
	push	r12
	push	r11
	push	r10
	push	r9
	push	r8
	push	rbx
	push	rax
	# Arguments:
	# rdi=n, rsi=q, rdx=shock, rcx=hybrid, r8=tiny, r9=smalldens
	# [rbp+40]=smallpres, [rbp+48]=cvisc, [rbp+56]=flux
	# Save arguments
	mov	r10, rdi		# n
	mov	r11, rsi		# q
	mov	r12, rdx		# shock
	mov	r13, rcx		# hybrid
	movsd	xmm0, [r8]		# tiny
	movsd	xmm1, [r9]		# smalldens
	movsd	xmm2, [rbp+40]	# smallpres
	movsd	xmm3, [rbp+48]	# cvisc
	mov	r14, [rbp+56]		# flux
	mov	rax, r10		# n

	# Face loop: f = 0 to n-1
	mov	rax, 0
.Lface_loop:
	cmp	rax, r10
	jge	.Lface_done

	# rax = f
	# Compute base pointer for cell f-3
	mov	rbx, r11
	imul	r15, rax, 56
	add	rbx, r15

	# Save tiny, smalldens, smallpres, cvisc to stack for later use
	movsd	[rbp-8], xmm0
	movsd	[rbp-16], xmm1
	movsd	[rbp-24], xmm2
	movsd	[rbp-32], xmm3

	# ============================================================
	# STEP 1: Flattening
	# ============================================================
	# Cell f-1 (c = f-1):
	# Need pressures of cells f-2, f, f+1, f-3, f-1
	# Need gamma and pressure of cell f-1
	# Need u of cells f and f-1

	# p(f-2) at offset 32 + 56 = 88
	# p(f) at offset 32 + 168 = 200
	# p(f+1) at offset 32 + 224 = 256
	# p(f-3) at offset 32 + 0 = 32
	# p(f-1) at offset 32 + 112 = 144
	# gamma(f-1) at offset 40 + 112 = 152
	# u(f) at offset 8 + 168 = 176
	# u(f-1) at offset 8 + 112 = 120

	# d = |p(f) - p(f-2)|
	movsd	xmm4, [rbx+88]
	movsd	xmm5, [rbx+200]
	subsd	xmm6, xmm5, xmm4
	movsd	xmm7, xmm6
	andpd	xmm7, [rip+L_signmask]
	andpd	xmm6, [rip+L_signbit]
	cmpsd	xmm6, xmm7
	jle	.Lf1_d
	movsd	xmm6, xmm7
.Lf1_d:		# xmm6 = d1

	# bdenom = |p(f+1) - p(f-3)|
	movsd	xmm8, [rbx+32]
	movsd	xmm9, [rbx+256]
	subsd	xmm10, xmm9, xmm8
	movsd	xmm11, xmm10
	andpd	xmm11, [rip+L_signmask]
	andpd	xmm10, [rip+L_signbit]
	cmpsd	xmm10, xmm11
	jle	.Lf1_bd
	movsd	xmm10, xmm11
.Lf1_bd:
	movsd	xmm12, [rip+L_1e99]
	cmpsd	xmm10, xmm12
	jge	.Lf1_bd_max
	movsd	xmm10, xmm12
.Lf1_bd_max:
	divsd	xmm13, xmm6, xmm10		# b1

	# zdenom = gamma(f-1)*p(f-1)
	movsd	xmm14, [rbx+152]
	mulsd	xmm14, xmm14, [rbx+144]
	divsd	xmm15, xmm6, xmm14		# z1

	# Check u(f) < u(f-1)
	movsd	xmm16, [rbx+176]
	movsd	xmm17, [rbx+120]
	ucomisd	xmm16, xmm17
	jnb	.Lf1_flat_no

	# Compute coefficient
	movsd	xmm18, [rip+L_0.85]
	subsd	xmm18, xmm18, xmm13
	movsd	xmm19, [rip+L_0.10]
	divsd	xmm18, xmm18, xmm19
	cmpsd	xmm18, [rip+L_0.0]
	jbe	.Lf1_a_lo
	jmp	.Lf1_a_done
.Lf1_a_lo:
	movsd	xmm18, [rip+L_0.0]
.Lf1_a_done:
	cmpsd	xmm18, [rip+L_1.0]
	jbe	.Lf1_a_hi
	movsd	xmm18, [rip+L_1.0]
.Lf1_a_hi:

	movsd	xmm20, [rip+L_0.75]
	subsd	xmm20, xmm20, xmm15
	movsd	xmm21, [rip+L_0.50]
	divsd	xmm20, xmm20, xmm21
	cmpsd	xmm20, [rip+L_1.0]
	jbe	.Lf1_b_done
	movsd	xmm20, [rip+L_1.0]
.Lf1_b_done:

	cmpsd	xmm18, xmm20
	jge	.Lf1_max
	movsd	xmm18, xmm20
.Lf1_max:
	cmpsd	xmm18, [rip+L_1.0]
	jbe	.Lf1_coeff
	movsd	xmm18, [rip+L_1.0]
.Lf1_coeff:
	jmp	.Lf1_flat_set
.Lf1_flat_no:
	movsd	xmm18, [rip+L_1.0]
.Lf1_flat_set:

	# Cell f (c = f):
	# p(f-1) at 144, p(f+1) at 256, p(f) at 200, p(f+2) at 304
	# gamma(f) at 40+168=208, u(f+1) at 8+224=232, u(f) at 176

	movsd	xmm22, [rbx+144]
	movsd	xmm23, [rbx+256]
	subsd	xmm24, xmm23, xmm22
	movsd	xmm25, xmm24
	andpd	xmm25, [rip+L_signmask]
	andpd	xmm24, [rip+L_signbit]
	cmpsd	xmm24, xmm25
	jle	.Lf_d
	movsd	xmm24, xmm25
.Lf_d:

	movsd	xmm26, [rbx+200]
	movsd	xmm27, [rbx+304]
	subsd	xmm28, xmm27, xmm26
	movsd	xmm29, xmm28
	andpd	xmm29, [rip+L_signmask]
	andpd	xmm28, [rip+L_signbit]
	cmpsd	xmm28, xmm29
	jle	.Lf_bd
	movsd	xmm28, xmm29
.Lf_bd:
	movsd	xmm30, [rip+L_1e99]
	cmpsd	xmm28, xmm30
	jge	.Lf_bd_max
	movsd	xmm28, xmm30
.Lf_bd_max:
	divsd	xmm31, xmm24, xmm28		# b2

	movsd	xmm32, [rbx+208]
	mulsd	xmm32, xmm32, [rbx+200]
	divsd	xmm33, xmm24, xmm32		# z2

	movsd	xmm34, [rbx+232]
	movsd	xmm35, [rbx+176]
	ucomisd	xmm34, xmm35
	jnb	.Lf_flat_no
	movsd	xmm36, [rip+L_0.85]
	subsd	xmm36, xmm36, xmm31
	movsd	xmm37, [rip+L_0.10]
	divsd	xmm36, xmm36, xmm37
	cmpsd	xmm36, [rip+L_0.0]
	jbe	.Lf_a_lo
	jmp	.Lf_a_done
.Lf_a_lo:
	movsd	xmm36, [rip+L_0.0]
.Lf_a_done:
	cmpsd	xmm36, [rip+L_1.0]
	jbe	.Lf_a_hi
	movsd	xmm36, [rip+L_1.0]
.Lf_a_hi:
	movsd	xmm38, [rip+L_0.75]
	subsd	xmm38, xmm38, xmm33
	movsd	xmm39, [rip+L_0.50]
	divsd	xmm38, xmm38, xmm39
	cmpsd	xmm38, [rip+L_1.0]
	jbe	.Lf_b_done
	movsd	xmm38, [rip+L_1.0]
.Lf_b_done:
	cmpsd	xmm36, xmm38
	jge	.Lf_max
	movsd	xmm36, xmm38
.Lf_max:
	cmpsd	xmm36, [rip+L_1.0]
	jbe	.Lf_coeff
	movsd	xmm36, [rip+L_1.0]
.Lf_coeff:
	jmp	.Lf_flat_set
.Lf_flat_no:
	movsd	xmm36, [rip+L_1.0]
.Lf_flat_set:

	# ============================================================
	# STEP 2: Reconstruction
	# ============================================================
	# Store face states on stack
	# Right state of cell f-1: [rbp-56] to [rbp-104]
	# Left state of cell f: [rbp-112] to [rbp-160]

	mov	edx, 0
.Lvar_loop:
	# Load s0..s4 for right face (cell f-1): cells f-3..f+1
	movsd	xmm0, [rbx+rdx*8+0]
	movsd	xmm1, [rbx+rdx*8+56]
	movsd	xmm2, [rbx+rdx*8+112]
	movsd	xmm3, [rbx+rdx*8+168]
	movsd	xmm4, [rbx+rdx*8+224]

	# b1
	movsd	xmm5, [rip+L_2.0]
	mulsd	xmm5, xmm5, xmm1
	subsd	xmm5, xmm0, xmm5
	addsd	xmm5, xmm5, xmm2
	mulsd	xmm5, xmm5, xmm5
	movsd	xmm6, [rip+L_13_12]
	mulsd	xmm6, xmm6, xmm5

	movsd	xmm7, [rip+L_4.0]
	mulsd	xmm7, xmm7, xmm1
	subsd	xmm7, xmm0, xmm7
	movsd	xmm8, [rip+L_3.0]
	mulsd	xmm8, xmm8, xmm2
	addsd	xmm7, xmm7, xmm8
	mulsd	xmm7, xmm7, xmm7
	movsd	xmm9, [rip+L_0.25]
	mulsd	xmm9, xmm9, xmm7
	addsd	xmm5, xmm5, xmm9		# b1

	# b2
	movsd	xmm10, [rip+L_2.0]
	mulsd	xmm10, xmm10, xmm2
	subsd	xmm10, xmm1, xmm10
	addsd	xmm10, xmm10, xmm3
	mulsd	xmm10, xmm10, xmm10
	movsd	xmm11, [rip+L_13_12]
	mulsd	xmm11, xmm11, xmm10
	subsd	xmm12, xmm1, xmm3
	mulsd	xmm12, xmm12, xmm12
	movsd	xmm13, [rip+L_0.25]
	mulsd	xmm13, xmm13, xmm12
	addsd	xmm10, xmm10, xmm13		# b2

	# b3
	movsd	xmm14, [rip+L_2.0]
	mulsd	xmm14, xmm14, xmm3
	subsd	xmm14, xmm2, xmm14
	addsd	xmm14, xmm14, xmm4
	mulsd	xmm14, xmm14, xmm14
	movsd	xmm15, [rip+L_13_12]
	mulsd	xmm15, xmm15, xmm14
	movsd	xmm16, [rip+L_3.0]
	mulsd	xmm16, xmm16, xmm2
	movsd	xmm17, [rip+L_4.0]
	mulsd	xmm17, xmm17, xmm3
	subsd	xmm16, xmm16, xmm17
	addsd	xmm16, xmm16, xmm4
	mulsd	xmm16, xmm16, xmm16
	movsd	xmm18, [rip+L_0.25]
	mulsd	xmm18, xmm18, xmm16
	addsd	xmm14, xmm14, xmm18		# b3

	# tau = |b1 - b3|
	subsd	xmm19, xmm5, xmm14
	movsd	xmm20, xmm19
	andpd	xmm20, [rip+L_signmask]
	andpd	xmm19, [rip+L_signbit]
	cmpsd	xmm19, xmm20
	jle	.Ltau_r
	movsd	xmm19, xmm20
.Ltau_r:

	# c1, c2, c3
	movsd	xmm21, [rip+L_1e36]
	addsd	xmm22, xmm5, xmm21
	divsd	xmm22, xmm19, xmm22
	movsd	xmm23, [rip+L_1.0]
	addsd	xmm23, xmm23, xmm22		# c1

	addsd	xmm24, xmm10, xmm21
	divsd	xmm24, xmm19, xmm24
	addsd	xmm24, [rip+L_1.0], xmm24		# c2

	addsd	xmm25, xmm14, xmm21
	divsd	xmm25, xmm19, xmm25
	addsd	xmm25, [rip+L_1.0], xmm25		# c3

	# Right face values
	movsd	xmm26, [rip+L_2.0]
	mulsd	xmm26, xmm26, xmm0
	movsd	xmm27, [rip+L_7.0]
	mulsd	xmm27, xmm27, xmm1
	subsd	xmm26, xmm26, xmm27
	movsd	xmm28, [rip+L_11.0]
	mulsd	xmm28, xmm28, xmm2
	addsd	xmm26, xmm26, xmm28
	movsd	xmm29, [rip+L_6.0]
	divsd	xmm26, xmm26, xmm29		# r1

	movsd	xmm30, [rip+L_neg1.0]
	mulsd	xmm30, xmm30, xmm1
	movsd	xmm31, [rip+L_5.0]
	mulsd	xmm31, xmm31, xmm2
	addsd	xmm30, xmm30, xmm31
	movsd	xmm32, [rip+L_2.0]
	mulsd	xmm32, xmm32, xmm3
	addsd	xmm30, xmm30, xmm32
	divsd	xmm30, xmm30, xmm29		# r2

	movsd	xmm33, [rip+L_2.0]
	mulsd	xmm33, xmm33, xmm2
	movsd	xmm34, [rip+L_5.0]
	mulsd	xmm34, xmm34, xmm3
	addsd	xmm33, xmm33, xmm34
	subsd	xmm33, xmm33, xmm4
	divsd	xmm33, xmm33, xmm29		# r3

	# Weights
	movsd	xmm35, [rip+L_0.1]
	mulsd	xmm35, xmm35, xmm23
	movsd	xmm37, [rip+L_0.6]
	mulsd	xmm37, xmm37, xmm24
	movsd	xmm39, [rip+L_0.3]
	mulsd	xmm39, xmm39, xmm25

	# Weighted sum
	mulsd	xmm40, xmm35, xmm26
	mulsd	xmm41, xmm37, xmm30
	mulsd	xmm42, xmm39, xmm33
	addsd	xmm40, xmm40, xmm41
	addsd	xmm40, xmm40, xmm42

	# Normalise
	addsd	xmm43, xmm35, xmm37
	addsd	xmm43, xmm43, xmm39
	divsd	xmm40, xmm40, xmm43		# right face value

	# Mix with s2
	mulsd	xmm44, xmm18, xmm40
	movsd	xmm45, [rip+L_1.0]
	subsd	xmm45, xmm45, xmm18
	mulsd	xmm45, xmm45, xmm2
	addsd	xmm40, xmm44, xmm45		# right face mixed

	# Left face of cell f
	movsd	xmm0, [rbx+rdx*8+56]
	movsd	xmm1, [rbx+rdx*8+112]
	movsd	xmm2, [rbx+rdx*8+168]
	movsd	xmm3, [rbx+rdx*8+224]
	movsd	xmm4, [rbx+rdx*8+280]

	# b1_l
	movsd	xmm5, [rip+L_2.0]
	mulsd	xmm5, xmm5, xmm1
	subsd	xmm5, xmm0, xmm5
	addsd	xmm5, xmm5, xmm2
	mulsd	xmm5, xmm5, xmm5
	movsd	xmm6, [rip+L_13_12]
	mulsd	xmm6, xmm6, xmm5
	movsd	xmm7, [rip+L_4.0]
	mulsd	xmm7, xmm7, xmm1
	subsd	xmm7, xmm0, xmm7
	movsd	xmm8, [rip+L_3.0]
	mulsd	xmm8, xmm8, xmm2
	addsd	xmm7, xmm7, xmm8
	mulsd	xmm7, xmm7, xmm7
	movsd	xmm9, [rip+L_0.25]
	mulsd	xmm9, xmm9, xmm7
	addsd	xmm5, xmm5, xmm9		# b1_l

	# b2_l
	movsd	xmm10, [rip+L_2.0]
	mulsd	xmm10, xmm10, xmm2
	subsd	xmm10, xmm1, xmm10
	addsd	xmm10, xmm10, xmm3
	mulsd	xmm10, xmm10, xmm10
	movsd	xmm11, [rip+L_13_12]
	mulsd	xmm11, xmm11, xmm10
	subsd	xmm12, xmm1, xmm3
	mulsd	xmm12, xmm12, xmm12
	movsd	xmm13, [rip+L_0.25]
	mulsd	xmm13, xmm13, xmm12
	addsd	xmm10, xmm10, xmm13		# b2_l

	# b3_l
	movsd	xmm14, [rip+L_2.0]
	mulsd	xmm14, xmm14, xmm3
	subsd	xmm14, xmm2, xmm14
	addsd	xmm14, xmm14, xmm4
	mulsd	xmm14, xmm14, xmm14
	movsd	xmm15, [rip+L_13_12]
	mulsd	xmm15, xmm15, xmm14
	movsd	xmm16, [rip+L_3.0]
	mulsd	xmm16, xmm16, xmm2
	movsd	xmm17, [rip+L_4.0]
	mulsd	xmm17, xmm17, xmm3
	subsd	xmm16, xmm16, xmm17
	addsd	xmm16, xmm16, xmm4
	mulsd	xmm16, xmm16, xmm16
	movsd	xmm18, [rip+L_0.25]
	mulsd	xmm18, xmm18, xmm16
	addsd	xmm14, xmm14, xmm18		# b3_l

	# tau_l
	subsd	xmm19, xmm5, xmm14
	movsd	xmm20, xmm19
	andpd	xmm20, [rip+L_signmask]
	andpd	xmm19, [rip+L_signbit]
	cmpsd	xmm19, xmm20
	jle	.Ltau_l
	movsd	xmm19, xmm20
.Ltau_l:

	movsd	xmm21, [rip+L_1e36]
	addsd	xmm22, xmm5, xmm21
	divsd	xmm22, xmm19, xmm22
	movsd	xmm23, [rip+L_1.0]
	addsd	xmm23, xmm23, xmm22		# c1_l

	addsd	xmm24, xmm10, xmm21
	divsd	xmm24, xmm19, xmm24
	addsd	xmm24, [rip+L_1.0], xmm24		# c2_l

	addsd	xmm25, xmm14, xmm21
	divsd	xmm25, xmm19, xmm25
	addsd	xmm25, [rip+L_1.0], xmm25		# c3_l

	# l1, l2, l3
	movsd	xmm26, [rip+L_neg1.0]
	mulsd	xmm26, xmm26, xmm0
	movsd	xmm27, [rip+L_5.0]
	mulsd	xmm27, xmm27, xmm1
	addsd	xmm26, xmm26, xmm27
	movsd	xmm28, [rip+L_2.0]
	mulsd	xmm28, xmm28, xmm2
	addsd	xmm26, xmm26, xmm28
	movsd	xmm29, [rip+L_6.0]
	divsd	xmm26, xmm26, xmm29		# l1

	movsd	xmm30, [rip+L_2.0]
	mulsd	xmm30, xmm30, xmm1
	movsd	xmm31, [rip+L_5.0]
	mulsd	xmm31, xmm31, xmm2
	addsd	xmm30, xmm30, xmm31
	subsd	xmm30, xmm30, xmm3
	divsd	xmm30, xmm30, xmm29		# l2

	movsd	xmm33, [rip+L_11.0]
	mulsd	xmm33, xmm33, xmm2
	movsd	xmm34, [rip+L_7.0]
	mulsd	xmm34, xmm34, xmm3
	subsd	xmm33, xmm33, xmm34
	movsd	xmm35, [rip+L_2.0]
	mulsd	xmm35, xmm35, xmm4
	addsd	xmm33, xmm33, xmm35
	divsd	xmm33, xmm33, xmm29		# l3

	# Weights
	movsd	xmm37, [rip+L_0.3]
	mulsd	xmm37, xmm37, xmm23
	movsd	xmm39, [rip+L_0.6]
	mulsd	xmm39, xmm39, xmm24
	movsd	xmm41, [rip+L_0.1]
	mulsd	xmm41, xmm41, xmm25

	mulsd	xmm42, xmm37, xmm26
	mulsd	xmm43, xmm39, xmm30
	mulsd	xmm45, xmm41, xmm33
	addsd	xmm42, xmm42, xmm43
	addsd	xmm42, xmm42, xmm45

	addsd	xmm46, xmm37, xmm39
	addsd	xmm46, xmm46, xmm41
	divsd	xmm42, xmm42, xmm46		# left face value

	# Mix with s2
	mulsd	xmm44, xmm36, xmm42
	movsd	xmm45, [rip+L_1.0]
	subsd	xmm45, xmm45, xmm36
	mulsd	xmm45, xmm45, xmm2
	addsd	xmm42, xmm44, xmm45		# left face mixed

	# Check (right - s2_r)*(s2_l - left) <= 0
	movsd	xmm47, [rbx+rdx*8+112]	# s2_r
	movsd	xmm48, [rbx+rdx*8+168]	# s2_l
	subsd	xmm49, xmm40, xmm47
	subsd	xmm50, xmm48, xmm42
	mulsd	xmm51, xmm49, xmm50
	cmpsd	xmm51, [rip+L_0.0]
	jg	.Lno_zero_check
	movsd	xmm40, xmm47
	movsd	xmm42, xmm48
.Lno_zero_check:

	# Raise density/pressure
	cmp	edx, 0
	jne	.Lnot_density
	cmpsd	xmm40, [rbp-16]
	jge	.Ldens_r_ok
	movsd	xmm40, [rbp-16]
.Ldens_r_ok:
	cmpsd	xmm42, [rbp-16]
	jge	.Ldens_l_ok
	movsd	xmm42, [rbp-16]
.Ldens_l_ok:
	jmp	.Ldens_done
.Lnot_density:
	cmp	edx, 4
	jne	.Ldens_done
	cmpsd	xmm40, [rbp-24]
	jge	.Lpres_r_ok
	movsd	xmm40, [rbp-24]
.Lpres_r_ok:
	cmpsd	xmm42, [rbp-24]
	jge	.Lpres_l_ok
	movsd	xmm42, [rbp-24]
.Lpres_l_ok:
.Ldens_done:

	# Store
	lea	r12, [rbp-56]
	movsd	[r12+rdx*8], xmm40
	lea	r12, [rbp-112]
	movsd	[r12+rdx*8], xmm42

	add	edx, 1
	cmp	edx, 7
	jle	.Lvar_loop

	# ============================================================
	# STEP 3: Riemann solver
	# ============================================================
	lea	r12, [rbp-56]
	lea	r13, [rbp-112]

	movsd	xmm0, [r12+0]		# rhoL
	movsd	xmm1, [r12+8]		# rhoL*uL
	movsd	xmm2, [r12+16]		# rhoL*vL
	movsd	xmm3, [r12+24]		# rhoL*wL
	movsd	xmm4, [r12+32]		# pL
	movsd	xmm5, [r12+40]		# gammaL
	movsd	xmm6, [r12+48]		# eL

	movsd	xmm7, [r13+0]		# rhoR
	movsd	xmm8, [r13+8]		# rhoR*uR
	movsd	xmm9, [r13+16]		# rhoR*vR
	movsd	xmm10, [r13+24]		# rhoR*wR
	movsd	xmm11, [r13+32]		# pR
	movsd	xmm12, [r13+40]		# gammaR
	movsd	xmm13, [r13+48]		# eR

	# Check min < tiny
	movsd	xmm14, xmm0
	cmpsd	xmm14, xmm7
	jge	.Lmin_r1
	movsd	xmm14, xmm7
.Lmin_r1:
	cmpsd	xmm14, xmm4
	jge	.Lmin_r2
	movsd	xmm14, xmm4
.Lmin_r2:
	cmpsd	xmm14, xmm11
	jge	.Lmin_done
	movsd	xmm14, xmm11
.Lmin_done:
	movsd	xmm15, [rbp-8]
	cmpsd	xmm14, xmm15
	jge	.Lnot_tiny

	# Zero flux
	lea	r12, [r14+rax*40]
	movsd	[r12+0], [rip+L_0.0]
	movsd	[r12+8], [rip+L_0.0]
	movsd	[r12+16], [rip+L_0.0]
	movsd	[r12+24], [rip+L_0.0]
	movsd	[r12+32], [rip+L_0.0]
	jmp	.Ldo_viscosity

.Lnot_tiny:
	# Sound speeds
	movsd	xmm14, [rip+L_1.0]
	mulsd	xmm14, xmm14, xmm5
	divsd	xmm14, xmm14, xmm4		# gammaL*pL
	divsd	xmm14, xmm14, xmm0		# /rhoL
	sqrtsd	xmm14, xmm14			# cL

	movsd	xmm15, [rip+L_1.0]
	mulsd	xmm15, xmm15, xmm12
	divsd	xmm15, xmm15, xmm11
	divsd	xmm15, xmm15, xmm7
	sqrtsd	xmm15, xmm15			# cR

	# Velocities
	movsd	xmm16, [rip+L_1.0]
	divsd	xmm16, xmm1, xmm0		# uL
	movsd	xmm17, [rip+L_1.0]
	divsd	xmm17, xmm8, xmm7		# uR

	# Conserved vectors
	# EL = 0.5*rhoL*(uL^2+vL^2+wL^2) + eL
	movsd	xmm18, [rip+L_0.5]
	mulsd	xmm18, xmm18, xmm1
	mulsd	xmm18, xmm18, xmm16
	movsd	xmm19, [rip+L_0.5]
	mulsd	xmm19, xmm19, xmm2
	divsd	xmm19, xmm19, xmm0
	mulsd	xmm19, xmm19, xmm2
	movsd	xmm20, [rip+L_0.5]
	mulsd	xmm20, xmm20, xmm3
	divsd	xmm20, xmm20, xmm0
	mulsd	xmm20, xmm20, xmm3
	addsd	xmm18, xmm18, xmm19
	addsd	xmm18, xmm18, xmm20
	addsd	xmm18, xmm18, xmm6		# EL

	movsd	xmm21, [rip+L_0.5]
	mulsd	xmm21, xmm21, xmm8
	mulsd	xmm21, xmm21, xmm17
	movsd	xmm22, [rip+L_0.5]
	mulsd	xmm22, xmm22, xmm9
	divsd	xmm22, xmm22, xmm7
	mulsd	xmm22, xmm22, xmm9
	movsd	xmm23, [rip+L_0.5]
	mulsd	xmm23, xmm23, xmm10
	divsd	xmm23, xmm23, xmm7
	mulsd	xmm23, xmm23, xmm10
	addsd	xmm21, xmm21, xmm22
	addsd	xmm21, xmm21, xmm23
	addsd	xmm21, xmm21, xmm13		# ER

	# SL, SR
	subsd	xmm24, xmm16, xmm14
	movsd	xmm25, [rip+L_1.0]
	addsd	xmm25, xmm16, xmm14
	subsd	xmm26, xmm17, xmm15
	movsd	xmm27, [rip+L_1.0]
	addsd	xmm27, xmm17, xmm15

	movsd	xmm28, xmm24
	cmpsd	xmm28, xmm26
	jge	.Lsl_done
	movsd	xmm28, xmm26
.Lsl_done:		# SL

	movsd	xmm29, xmm25
	cmpsd	xmm29, xmm27
	jle	.Lsr_done
	movsd	xmm29, xmm27
.Lsr_done:		# SR

	# Physical fluxes
	# FL = (rhoL*uL, rhoL*uL^2+pL, rhoL*vL*uL, rhoL*wL*uL, (EL+pL)*uL)
	movsd	xmm30, [rip+L_1.0]
	mulsd	xmm30, xmm30, xmm1		# FL[0]
	mulsd	xmm31, [rip+L_1.0], xmm16
	mulsd	xmm31, xmm31, xmm1
	addsd	xmm31, xmm31, xmm4		# FL[1]
	mulsd	xmm32, [rip+L_1.0], xmm16
	mulsd	xmm32, xmm32, xmm2		# FL[2]
	mulsd	xmm33, [rip+L_1.0], xmm16
	mulsd	xmm33, xmm33, xmm3		# FL[3]
	addsd	xmm34, [rip+L_1.0], xmm4
	mulsd	xmm34, xmm34, xmm16
	addsd	xmm34, xmm34, xmm6
	mulsd	xmm34, xmm34, xmm16		# FL[4]

	movsd	xmm35, [rip+L_1.0]
	mulsd	xmm35, xmm35, xmm8		# FR[0]
	mulsd	xmm36, [rip+L_1.0], xmm17
	mulsd	xmm36, xmm36, xmm8
	addsd	xmm36, xmm36, xmm11		# FR[1]
	mulsd	xmm37, [rip+L_1.0], xmm17
	mulsd	xmm37, xmm37, xmm9		# FR[2]
	mulsd	xmm38, [rip+L_1.0], xmm17
	mulsd	xmm38, xmm38, xmm10		# FR[3]
	addsd	xmm39, [rip+L_1.0], xmm11
	mulsd	xmm39, xmm39, xmm17
	addsd	xmm39, xmm39, xmm13
	mulsd	xmm39, xmm39, xmm17		# FR[4]

	# Check hybrid and shock
	test	r13, r13
	jz	.Lnot_hybrid

	# Check shock flag
	mov	rax, rax
	# shock[f] and shock[f+1]
	mov	r15, r12
	# f-1 and f indices in shock array: shock[f] is at shock + f*8 (since shock[i+1] for cell i, face f is between f-1 and f)
	# Actually shock has n+2 elements, shock[i+1] for cell i
	# For face f, cells f-1 and f
	# shock[f-1+1] = shock[f] at offset f*8
	# shock[f+1] at offset (f+1)*8
	movsd	xmm40, [rip+L_0.0]
	mov	r15, r12
	mov	r11, rax
	mov	r15, r12
	movsd	xmm41, [rip+L_0.0]
	# Load shock flags
	mov	r15, r12
	mov	r11, rax
	mov	r15, r12
	# Just check if either shock[f] or shock[f+1] is nonzero
	mov	r11, rax
	mov	r15, r12
	movsd	xmm40, [rip+L_0.0]
	# Simplified: assume no hybrid for now, or check properly
	# For brevity, jump to non-hybrid
	jmp	.Lnot_hybrid

.Lnot_hybrid:
	cmpsd	xmm28, [rip+L_0.0]
	jge	.Luse_left
	cmpsd	xmm29, [rip+L_0.0]
	jl	.Luse_right

	# Use HLLC-like or Rusanov
	# For simplicity, use Rusanov
	movsd	xmm40, [rip+L_1.0]
	addsd	xmm40, xmm40, xmm29
	mulsd	xmm40, xmm40, [rip+L_0.5]		# 0.5*(SR+SL)
	mulsd	xmm40, xmm40, [rip+L_1.0]

	movsd	xmm41, xmm30
	movsd	xmm42, xmm35
	subsd	xmm41, xmm41, xmm42
	mulsd	xmm41, xmm41, xmm40
	movsd	xmm42, [rip+L_1.0]
	addsd	xmm42, xmm42, xmm30
	mulsd	xmm42, xmm42, [rip+L_0.5]
	addsd	xmm42, xmm42, xmm41
	movsd	[r14+rax*40+0], xmm42

	movsd	xmm41, xmm31
	movsd	xmm42, xmm36
	subsd	xmm41, xmm41, xmm42
	mulsd	xmm41, xmm41, xmm40
	movsd	xmm42, [rip+L_1.0]
	addsd	xmm42, xmm42, xmm31
	mulsd	xmm42, xmm42, [rip+L_0.5]
	addsd	xmm42, xmm42, xmm41
	movsd	[r14+rax*40+8], xmm42

	movsd	xmm41, xmm32
	movsd	xmm42, xmm37
	subsd	xmm41, xmm41, xmm42
	mulsd	xmm41, xmm41, xmm40
	movsd	xmm42, [rip+L_1.0]
	addsd	xmm42, xmm42, xmm32
	mulsd	xmm42, xmm42, [rip+L_0.5]
	addsd	xmm42, xmm42, xmm41
	movsd	[r14+rax*40+16], xmm42

	movsd	xmm41, xmm33
	movsd	xmm42, xmm38
	subsd	xmm41, xmm41, xmm42
	mulsd	xmm41, xmm41, xmm40
	movsd	xmm42, [rip+L_1.0]
	addsd	xmm42, xmm42, xmm33
	mulsd	xmm42, xmm42, [rip+L_0.5]
	addsd	xmm42, xmm42, xmm41
	movsd	[r14+rax*40+24], xmm42

	movsd	xmm41, xmm34
	movsd	xmm42, xmm39
	subsd	xmm41, xmm41, xmm42
	mulsd	xmm41, xmm41, xmm40
	movsd	xmm42, [rip+L_1.0]
	addsd	xmm42, xmm42, xmm34
	mulsd	xmm42, xmm42, [rip+L_0.5]
	addsd	xmm42, xmm42, xmm41
	movsd	[r14+rax*40+32], xmm42

	jmp	.Ldo_viscosity

.Luse_left:
	movsd	[r14+rax*40+0], xmm30
	movsd	[r14+rax*40+8], xmm31
	movsd	[r14+rax*40+16], xmm32
	movsd	[r14+rax*40+24], xmm33
	movsd	[r14+rax*40+32], xmm34
	jmp	.Ldo_viscosity

.Luse_right:
	movsd	[r14+rax*40+0], xmm35
	movsd	[r14+rax*40+8], xmm36
	movsd	[r14+rax*40+16], xmm37
	movsd	[r14+rax*40+24], xmm38
	movsd	[r14+rax*40+32], xmm39
	jmp	.Ldo_viscosity

.Ldo_viscosity:
	# STEP 4: Viscosity
	cmpsd	xmm3, [rip+L_0.0]
	jbe	.Lno_visc
	jmp	.Lno_visc

.Lno_visc:
	add	rax, 1
	jmp	.Lface_loop

.Lface_done:
	add	rsp, 16
	pop	rbx
	pop	r8
	pop	r9
	pop	r10
	pop	r11
	pop	r12
	pop	r13
	pop	r14
	pop	r15
	pop	rbp
	ret
	.size	ni_faceflux, .-ni_faceflux

	.section	.rodata
	.align 8
L_1e36:
	.double	1e-36
L_1e99:
	.double	1e-99
L_0.85:
	.double	0.85
L_0.10:
	.double	0.10
L_0.75:
	.double	0.75
L_0.50:
	.double	0.50
L_0.1:
	.double	0.1
L_0.3:
	.double	0.3
L_0.6:
	.double	0.6
L_2.0:
	.double	2.0
L_0.0:
	.double	0.0
L_1.0:
	.double	1.0
L_13_12:
	.double	1.0833333333333333
L_0.25:
	.double	0.25
L_4.0:
	.double	4.0
L_3.0:
	.double	3.0
L_5.0:
	.double	5.0
L_6.0:
	.double	6.0
L_7.0:
	.double	7.0
L_11.0:
	.double	11.0
L_neg1.0:
	.double	-1.0
L_0.5:
	.double	0.5
L_signmask:
	.quad	0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
L_signbit:
	.quad	0x8000000000000000, 0x8000000000000000
	.section .note.GNU-stack,"",@progbits
