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
	# rdi = n, rsi = q, rdx = shock, rcx = hybrid
	# xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
	# r8 = flux

	mov	r10, rdi		# n
	mov	r11, rsi		# q
	mov	r12, rdx		# shock
	mov	r13, rcx		# hybrid
	mov	r14, r8		# flux

	# Save scalar double args
	# [rbp-8] = tiny
	# [rbp-16] = smalldens
	# [rbp-24] = smallpres
	# [rbp-32] = cvisc
	sub	rsp, 32
	movsd	[rsp], xmm0		# tiny
	movsd	[rsp+8], xmm1		# smalldens
	movsd	[rsp+16], xmm2		# smallpres
	movsd	[rsp+24], xmm3		# cvisc
	sub	rsp, 160		# space for face states (7*2 doubles = 112) + padding
	# Face states:
	# Right face of cell f-1: [rsp+0..55]  (7 doubles)
	# Left face of cell f:   [rsp+56..111] (7 doubles)
	# Variables at offset var*8 within each

	# Constants on stack
	# [rsp+112] = 1e-36
	# [rsp+120] = 1e-99
	# [rsp+128] = 0.85
	# [rsp+136] = 0.10
	# [rsp+144] = 0.75
	# [rsp+152] = 0.50
	# [rsp+160] = 0.1
	# [rsp+168] = 0.3
	# [rsp+176] = 0.6
	# [rsp+184] = 1.0
	# [rsp+192] = 0.0
	# [rsp+200] = 13/12
	# [rsp+208] = 0.25
	# [rsp+216] = 0.5
	# [rsp+224] = 2.0
	# [rsp+232] = 3.0
	# [rsp+240] = 4.0
	# [rsp+248] = 5.0
	# [rsp+256] = 6.0
	# [rsp+264] = 7.0
	# [rsp+272] = 11.0
	# [rsp+280] = signmask
	# [rsp+288] = signbit

	movsd	xmm0, [rip+.L_1e36]
	movsd	[rsp+112], xmm0
	movsd	xmm0, [rip+.L_1e99]
	movsd	[rsp+120], xmm0
	movsd	xmm0, [rip+.L_0p85]
	movsd	[rsp+128], xmm0
	movsd	xmm0, [rip+.L_0p10]
	movsd	[rsp+136], xmm0
	movsd	xmm0, [rip+.L_0p75]
	movsd	[rsp+144], xmm0
	movsd	xmm0, [rip+.L_0p50]
	movsd	[rsp+152], xmm0
	movsd	xmm0, [rip+.L_0p1]
	movsd	[rsp+160], xmm0
	movsd	xmm0, [rip+.L_0p3]
	movsd	[rsp+168], xmm0
	movsd	xmm0, [rip+.L_0p6]
	movsd	[rsp+176], xmm0
	movsd	xmm0, [rip+.L_1.0]
	movsd	[rsp+184], xmm0
	movsd	xmm0, [rip+.L_0.0]
	movsd	[rsp+192], xmm0
	movsd	xmm0, [rip+.L_13_12]
	movsd	[rsp+200], xmm0
	movsd	xmm0, [rip+.L_0p25]
	movsd	[rsp+208], xmm0
	movsd	xmm0, [rip+.L_0p5]
	movsd	[rsp+216], xmm0
	movsd	xmm0, [rip+.L_2.0]
	movsd	[rsp+224], xmm0
	movsd	xmm0, [rip+.L_3.0]
	movsd	[rsp+232], xmm0
	movsd	xmm0, [rip+.L_4.0]
	movsd	[rsp+240], xmm0
	movsd	xmm0, [rip+.L_5.0]
	movsd	[rsp+248], xmm0
	movsd	xmm0, [rip+.L_6.0]
	movsd	[rsp+256], xmm0
	movsd	xmm0, [rip+.L_7.0]
	movsd	[rsp+264], xmm0
	movsd	xmm0, [rip+.L_11.0]
	movsd	[rsp+272], xmm0

	# Face loop: f = 0 to n
	mov	rax, 0
.Lface_loop:
	cmp	rax, r10
	jg	.Lface_done

	# f = rax
	mov	rbx, r11		# q
	mov	r15, rax
	imul	r15, r15, 56		# 56*f

	# ============================================================
	# STEP 1: Flattening
	# ============================================================
	# For cell c = f-1:
	# p(f) = q + 56f + 200
	# p(f-2) = q + 56f + 88
	# p(f+1) = q + 56f + 256
	# p(f-3) = q + 56f + 32
	# gamma(f-1) = q + 56f + 152
	# p(f-1) = q + 56f + 144
	# u(f) = q + 56f + 176
	# u(f-1) = q + 56f + 120

	movsd	xmm0, [rbx+r15+200]		# p(f)
	movsd	xmm1, [rbx+r15+88]		# p(f-2)
	subsd	xmm2, xmm0, xmm1
	movsd	xmm3, xmm2
	andpd	xmm3, [rip+.L_signmask]
	andpd	xmm2, [rip+.L_signbit]
	cmpsd	xmm2, xmm3
	jle	.Ld1_ok
	movsd	xmm2, xmm3
.Ld1_ok:
	# xmm2 = d1 = |p(f) - p(f-2)|

	movsd	xmm3, [rbx+r15+256]		# p(f+1)
	movsd	xmm4, [rbx+r15+32]		# p(f-3)
	subsd	xmm5, xmm3, xmm4
	movsd	xmm6, xmm5
	andpd	xmm6, [rip+.L_signmask]
	andpd	xmm5, [rip+.L_signbit]
	cmpsd	xmm5, xmm6
	jle	.Lbd1_ok
	movsd	xmm5, xmm6
.Lbd1_ok:
	movsd	xmm7, [rsp+120]		# 1e-99
	cmpsd	xmm5, xmm7
	jge	.Lbd1_max
	movsd	xmm5, xmm7
.Lbd1_max:
	divsd	xmm8, xmm2, xmm5		# b1

	movsd	xmm9, [rbx+r15+152]		# gamma(f-1)
	movsd	xmm10, [rbx+r15+144]	# p(f-1)
	mulsd	xmm9, xmm9, xmm10
	divsd	xmm10, xmm2, xmm9		# z1

	movsd	xmm11, [rbx+r15+176]	# u(f)
	movsd	xmm12, [rbx+r15+120]	# u(f-1)
	ucomisd	xmm11, xmm12
	jnb	.Lf1_flat_no

	movsd	xmm13, [rsp+128]		# 0.85
	subsd	xmm13, xmm13, xmm8		# 0.85 - b1
	movsd	xmm14, [rsp+136]		# 0.10
	divsd	xmm13, xmm13, xmm14
	movsd	xmm15, [rsp+192]		# 0.0
	cmpsd	xmm13, xmm15
	jbe	.Lcl_lo1
	jmp	.Lcl_done1
.Lcl_lo1:
	movsd	xmm13, xmm15
.Lcl_done1:
	movsd	xmm15, [rsp+184]		# 1.0
	cmpsd	xmm13, xmm15
	jbe	.Lcl_hi1
	movsd	xmm13, xmm15
.Lcl_hi1:

	movsd	xmm16, [rsp+144]		# 0.75
	subsd	xmm16, xmm16, xmm10		# 0.75 - z1
	movsd	xmm17, [rsp+152]		# 0.50
	divsd	xmm16, xmm16, xmm17
	movsd	xmm18, [rsp+184]		# 1.0
	cmpsd	xmm16, xmm18
	jbe	.Lz_ok1
	movsd	xmm16, xmm18
.Lz_ok1:

	cmpsd	xmm13, xmm16
	jge	.Lmax1_done
	movsd	xmm13, xmm16
.Lmax1_done:
	cmpsd	xmm13, [rsp+184]
	jbe	.Lcoeff1_done
	movsd	xmm13, [rsp+184]
.Lcoeff1_done:
	jmp	.Lset_coeff1
.Lf1_flat_no:
	movsd	xmm13, [rsp+184]		# 1.0
.Lset_coeff1:

	# For cell c = f:
	# p(f+1) = q + 56f + 256
	# p(f-1) = q + 56f + 144
	# p(f+2) = q + 56f + 312
	# p(f-2) = q + 56f + 88
	# gamma(f) = q + 56f + 208
	# p(f) = q + 56f + 200
	# u(f+1) = q + 56f + 232
	# u(f) = q + 56f + 176

	movsd	xmm18, [rbx+r15+256]	# p(f+1)
	movsd	xmm19, [rbx+r15+144]	# p(f-1)
	subsd	xmm20, xmm18, xmm19
	movsd	xmm21, xmm20
	andpd	xmm21, [rip+.L_signmask]
	andpd	xmm20, [rip+.L_signbit]
	cmpsd	xmm20, xmm21
	jle	.Ld2_ok
	movsd	xmm20, xmm21
.Ld2_ok:

	movsd	xmm21, [rbx+r15+312]	# p(f+2)
	movsd	xmm22, [rbx+r15+88]	# p(f-2)
	subsd	xmm23, xmm21, xmm22
	movsd	xmm24, xmm23
	andpd	xmm24, [rip+.L_signmask]
	andpd	xmm23, [rip+.L_signbit]
	cmpsd	xmm23, xmm24
	jle	.Lbd2_ok
	movsd	xmm23, xmm24
.Lbd2_ok:
	movsd	xmm25, [rsp+120]		# 1e-99
	cmpsd	xmm23, xmm25
	jge	.Lbd2_max
	movsd	xmm23, xmm25
.Lbd2_max:
	divsd	xmm26, xmm20, xmm23		# b2

	movsd	xmm27, [rbx+r15+208]	# gamma(f)
	movsd	xmm28, [rbx+r15+200]	# p(f)
	mulsd	xmm27, xmm27, xmm28
	divsd	xmm28, xmm20, xmm27		# z2

	movsd	xmm29, [rbx+r15+232]	# u(f+1)
	movsd	xmm30, [rbx+r15+176]	# u(f)
	ucomisd	xmm29, xmm30
	jnb	.Lf_flat_no

	movsd	xmm31, [rsp+128]		# 0.85
	subsd	xmm31, xmm31, xmm26		# 0.85 - b2
	movsd	xmm32, [rsp+136]		# 0.10
	divsd	xmm31, xmm31, xmm32
	movsd	xmm33, [rsp+192]		# 0.0
	cmpsd	xmm31, xmm33
	jbe	.Lcl_lo2
	jmp	.Lcl_done2
.Lcl_lo2:
	movsd	xmm31, xmm33
.Lcl_done2:
	movsd	xmm33, [rsp+184]		# 1.0
	cmpsd	xmm31, xmm33
	jbe	.Lcl_hi2
	movsd	xmm31, xmm33
.Lcl_hi2:

	movsd	xmm34, [rsp+144]		# 0.75
	subsd	xmm34, xmm34, xmm28		# 0.75 - z2
	movsd	xmm35, [rsp+152]		# 0.50
	divsd	xmm34, xmm34, xmm35
	movsd	xmm36, [rsp+184]		# 1.0
	cmpsd	xmm34, xmm36
	jbe	.Lz_ok2
	movsd	xmm34, xmm36
.Lz_ok2:

	cmpsd	xmm31, xmm34
	jge	.Lmax2_done
	movsd	xmm31, xmm34
.Lmax2_done:
	cmpsd	xmm31, [rsp+184]
	jbe	.Lcoeff2_done
	movsd	xmm31, [rsp+184]
.Lcoeff2_done:
	jmp	.Lset_coeff2
.Lf_flat_no:
	movsd	xmm31, [rsp+184]		# 1.0
.Lset_coeff2:

	# ============================================================
	# STEP 2: Reconstruction
	# ============================================================
	mov	ecx, 0
.Lvar_loop:
	# ecx = variable index

	# Right face of cell f-1:
	# s0 = cell f-3: q + 56f + var*8
	# s1 = cell f-2: q + 56f + 56 + var*8
	# s2 = cell f-1: q + 56f + 112 + var*8
	# s3 = cell f:   q + 56f + 168 + var*8
	# s4 = cell f+1: q + 56f + 224 + var*8

	mov	r15, rax
	imul	r15, r15, 56

	movsd	xmm0, [rbx+r15+rcx*8]			# s0
	movsd	xmm1, [rbx+r15+56+rcx*8]			# s1
	movsd	xmm2, [rbx+r15+112+rcx*8]		# s2
	movsd	xmm3, [rbx+r15+168+rcx*8]		# s3
	movsd	xmm4, [rbx+r15+224+rcx*8]		# s4

	# b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
	movsd	xmm5, [rsp+224]		# 2.0
	mulsd	xmm5, xmm5, xmm1
	subsd	xmm5, xmm0, xmm5
	addsd	xmm5, xmm5, xmm2
	mulsd	xmm5, xmm5, xmm5
	movsd	xmm6, [rsp+200]		# 13/12
	mulsd	xmm6, xmm6, xmm5

	movsd	xmm7, [rsp+240]		# 4.0
	mulsd	xmm7, xmm7, xmm1
	subsd	xmm7, xmm0, xmm7
	movsd	xmm8, [rsp+232]		# 3.0
	mulsd	xmm8, xmm8, xmm2
	addsd	xmm7, xmm7, xmm8
	mulsd	xmm7, xmm7, xmm7
	movsd	xmm9, [rsp+208]		# 0.25
	mulsd	xmm9, xmm9, xmm7
	addsd	xmm5, xmm6, xmm9		# b1

	# b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
	movsd	xmm10, [rsp+224]		# 2.0
	mulsd	xmm10, xmm10, xmm2
	subsd	xmm10, xmm1, xmm10
	addsd	xmm10, xmm10, xmm3
	mulsd	xmm10, xmm10, xmm10
	movsd	xmm11, [rsp+200]		# 13/12
	mulsd	xmm11, xmm11, xmm10
	subsd	xmm12, xmm1, xmm3
	mulsd	xmm12, xmm12, xmm12
	movsd	xmm13, [rsp+208]		# 0.25
	mulsd	xmm13, xmm13, xmm12
	addsd	xmm10, xmm11, xmm13		# b2

	# b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
	movsd	xmm14, [rsp+224]		# 2.0
	mulsd	xmm14, xmm14, xmm3
	subsd	xmm14, xmm2, xmm14
	addsd	xmm14, xmm14, xmm4
	mulsd	xmm14, xmm14, xmm14
	movsd	xmm15, [rsp+200]		# 13/12
	mulsd	xmm15, xmm15, xmm14
	movsd	xmm16, [rsp+232]		# 3.0
	mulsd	xmm16, xmm16, xmm2
	movsd	xmm17, [rsp+240]		# 4.0
	mulsd	xmm17, xmm17, xmm3
	subsd	xmm16, xmm16, xmm17
	addsd	xmm16, xmm16, xmm4
	mulsd	xmm16, xmm16, xmm16
	movsd	xmm18, [rsp+208]		# 0.25
	mulsd	xmm18, xmm18, xmm16
	addsd	xmm14, xmm15, xmm18		# b3

	# tau = |b1 - b3|
	subsd	xmm19, xmm5, xmm14
	movsd	xmm20, xmm19
	andpd	xmm20, [rip+.L_signmask]
	andpd	xmm19, [rip+.L_signbit]
	cmpsd	xmm19, xmm20
	jle	.Ltau_ok
	movsd	xmm19, xmm20
.Ltau_ok:

	# c_k = 1 + tau/(b_k + 1e-36)
	movsd	xmm21, [rsp+112]		# 1e-36
	addsd	xmm22, xmm5, xmm21
	divsd	xmm22, xmm19, xmm22
	movsd	xmm23, [rsp+184]		# 1.0
	addsd	xmm23, xmm23, xmm22		# c1

	addsd	xmm24, xmm10, xmm21
	divsd	xmm24, xmm19, xmm24
	movsd	xmm25, [rsp+184]
	addsd	xmm25, xmm25, xmm24
	movsd	xmm24, xmm25			# c2

	addsd	xmm25, xmm14, xmm21
	divsd	xmm25, xmm19, xmm25
	movsd	xmm26, [rsp+184]
	addsd	xmm26, xmm26, xmm25
	movsd	xmm25, xmm26			# c3

	# Right face values:
	# r1 = (2*s0 - 7*s1 + 11*s2)/6
	movsd	xmm27, [rsp+224]		# 2.0
	mulsd	xmm27, xmm27, xmm0
	movsd	xmm28, [rsp+264]		# 7.0
	mulsd	xmm28, xmm28, xmm1
	subsd	xmm27, xmm27, xmm28
	movsd	xmm29, [rsp+272]		# 11.0
	mulsd	xmm29, xmm29, xmm2
	addsd	xmm27, xmm27, xmm29
	movsd	xmm30, [rsp+256]		# 6.0
	divsd	xmm27, xmm27, xmm30		# r1

	# r2 = (-s1 + 5*s2 + 2*s3)/6
	movsd	xmm31, xmm1
	andpd	xmm31, [rip+.L_signbit]
	movsd	xmm32, [rsp+248]		# 5.0
	mulsd	xmm32, xmm32, xmm2
	addsd	xmm31, xmm31, xmm32
	movsd	xmm33, [rsp+224]		# 2.0
	mulsd	xmm33, xmm33, xmm3
	addsd	xmm31, xmm31, xmm33
	divsd	xmm31, xmm31, xmm30		# r2

	# r3 = (2*s2 + 5*s3 - s4)/6
	movsd	xmm34, [rsp+224]		# 2.0
	mulsd	xmm34, xmm34, xmm2
	movsd	xmm35, [rsp+248]		# 5.0
	mulsd	xmm35, xmm35, xmm3
	addsd	xmm34, xmm34, xmm35
	subsd	xmm34, xmm34, xmm4
	divsd	xmm34, xmm34, xmm30		# r3

	# Weights: 0.1*c1, 0.6*c2, 0.3*c3
	movsd	xmm36, [rsp+160]		# 0.1
	mulsd	xmm36, xmm36, xmm23
	movsd	xmm37, [rsp+176]		# 0.6
	mulsd	xmm37, xmm37, xmm24
	movsd	xmm38, [rsp+168]		# 0.3
	mulsd	xmm38, xmm38, xmm25

	mulsd	xmm39, xmm36, xmm27
	mulsd	xmm40, xmm37, xmm31
	mulsd	xmm41, xmm38, xmm34
	addsd	xmm39, xmm39, xmm40
	addsd	xmm39, xmm39, xmm41

	addsd	xmm42, xmm36, xmm37
	addsd	xmm42, xmm42, xmm38
	divsd	xmm39, xmm39, xmm42		# reconstructed right face

	# Mix with s2 using coeff for cell f-1 (xmm13)
	movsd	xmm43, [rsp+184]		# 1.0
	subsd	xmm43, xmm43, xmm13		# 1 - coeff
	mulsd	xmm43, xmm43, xmm2		# (1-coeff)*s2
	mulsd	xmm44, xmm13, xmm39		# coeff * rec_val
	addsd	xmm39, xmm44, xmm43		# mixed right face

	# Store right face at [rsp + var*8]
	movsd	[rsp+rcx*8], xmm39

	# Left face of cell f:
	# s0 = cell f-2: q + 56f + 56 + var*8
	# s1 = cell f-1: q + 56f + 112 + var*8
	# s2 = cell f:   q + 56f + 168 + var*8
	# s3 = cell f+1: q + 56f + 224 + var*8
	# s4 = cell f+2: q + 56f + 280 + var*8

	movsd	xmm0, [rbx+r15+56+rcx*8]		# s0
	movsd	xmm1, [rbx+r15+112+rcx*8]	# s1
	movsd	xmm2, [rbx+r15+168+rcx*8]	# s2
	movsd	xmm3, [rbx+r15+224+rcx*8]	# s3
	movsd	xmm4, [rbx+r15+280+rcx*8]	# s4

	# b1_l
	movsd	xmm5, [rsp+224]		# 2.0
	mulsd	xmm5, xmm5, xmm1
	subsd	xmm5, xmm0, xmm5
	addsd	xmm5, xmm5, xmm2
	mulsd	xmm5, xmm5, xmm5
	movsd	xmm6, [rsp+200]		# 13/12
	mulsd	xmm6, xmm6, xmm5
	movsd	xmm7, [rsp+240]		# 4.0
	mulsd	xmm7, xmm7, xmm1
	subsd	xmm7, xmm0, xmm7
	movsd	xmm8, [rsp+232]		# 3.0
	mulsd	xmm8, xmm8, xmm2
	addsd	xmm7, xmm7, xmm8
	mulsd	xmm7, xmm7, xmm7
	movsd	xmm9, [rsp+208]		# 0.25
	mulsd	xmm9, xmm9, xmm7
	addsd	xmm5, xmm6, xmm9

	# b2_l
	movsd	xmm10, [rsp+224]		# 2.0
	mulsd	xmm10, xmm10, xmm2
	subsd	xmm10, xmm1, xmm10
	addsd	xmm10, xmm10, xmm3
	mulsd	xmm10, xmm10, xmm10
	movsd	xmm11, [rsp+200]		# 13/12
	mulsd	xmm11, xmm11, xmm10
	subsd	xmm12, xmm1, xmm3
	mulsd	xmm12, xmm12, xmm12
	movsd	xmm13, [rsp+208]		# 0.25
	mulsd	xmm13, xmm13, xmm12
	addsd	xmm10, xmm11, xmm13

	# b3_l
	movsd	xmm14, [rsp+224]		# 2.0
	mulsd	xmm14, xmm14, xmm3
	subsd	xmm14, xmm2, xmm14
	addsd	xmm14, xmm14, xmm4
	mulsd	xmm14, xmm14, xmm14
	movsd	xmm15, [rsp+200]		# 13/12
	mulsd	xmm15, xmm15, xmm14
	movsd	xmm16, [rsp+232]		# 3.0
	mulsd	xmm16, xmm16, xmm2
	movsd	xmm17, [rsp+240]		# 4.0
	mulsd	xmm17, xmm17, xmm3
	subsd	xmm16, xmm16, xmm17
	addsd	xmm16, xmm16, xmm4
	mulsd	xmm16, xmm16, xmm16
	movsd	xmm18, [rsp+208]		# 0.25
	mulsd	xmm18, xmm18, xmm16
	addsd	xmm14, xmm15, xmm18

	subsd	xmm19, xmm5, xmm14
	movsd	xmm20, xmm19
	andpd	xmm20, [rip+.L_signmask]
	andpd	xmm19, [rip+.L_signbit]
	cmpsd	xmm19, xmm20
	jle	.Ltau_l_ok
	movsd	xmm19, xmm20
.Ltau_l_ok:

	movsd	xmm21, [rsp+112]		# 1e-36
	addsd	xmm22, xmm5, xmm21
	divsd	xmm22, xmm19, xmm22
	movsd	xmm23, [rsp+184]
	addsd	xmm23, xmm23, xmm22

	addsd	xmm24, xmm10, xmm21
	divsd	xmm24, xmm19, xmm24
	movsd	xmm25, [rsp+184]
	addsd	xmm25, xmm25, xmm24
	movsd	xmm24, xmm25

	addsd	xmm25, xmm14, xmm21
	divsd	xmm25, xmm19, xmm25
	movsd	xmm26, [rsp+184]
	addsd	xmm26, xmm26, xmm25
	movsd	xmm25, xmm26

	# Left face values:
	# l1 = (-s0 + 5*s1 + 2*s2)/6
	movsd	xmm27, xmm0
	andpd	xmm27, [rip+.L_signbit]
	movsd	xmm28, [rsp+248]		# 5.0
	mulsd	xmm28, xmm28, xmm1
	addsd	xmm27, xmm27, xmm28
	movsd	xmm29, [rsp+224]		# 2.0
	mulsd	xmm29, xmm29, xmm2
	addsd	xmm27, xmm27, xmm29
	divsd	xmm27, xmm27, xmm30

	# l2 = (2*s1 + 5*s2 - s3)/6
	movsd	xmm31, [rsp+224]		# 2.0
	mulsd	xmm31, xmm31, xmm1
	movsd	xmm32, [rsp+248]		# 5.0
	mulsd	xmm32, xmm32, xmm2
	addsd	xmm31, xmm31, xmm32
	subsd	xmm31, xmm31, xmm3
	divsd	xmm31, xmm31, xmm30

	# l3 = (11*s2 - 7*s3 + 2*s4)/6
	movsd	xmm34, [rsp+272]		# 11.0
	mulsd	xmm34, xmm34, xmm2
	movsd	xmm35, [rsp+264]		# 7.0
	mulsd	xmm35, xmm35, xmm3
	subsd	xmm34, xmm34, xmm35
	movsd	xmm36, [rsp+224]		# 2.0
	mulsd	xmm36, xmm36, xmm4
	addsd	xmm34, xmm34, xmm36
	divsd	xmm34, xmm34, xmm30

	# Weights: 0.3*c1, 0.6*c2, 0.1*c3
	movsd	xmm37, [rsp+168]		# 0.3
	mulsd	xmm37, xmm37, xmm23
	movsd	xmm38, [rsp+176]		# 0.6
	mulsd	xmm38, xmm38, xmm24
	movsd	xmm39, [rsp+160]		# 0.1
	mulsd	xmm39, xmm39, xmm25

	mulsd	xmm40, xmm37, xmm27
	mulsd	xmm41, xmm38, xmm31
	mulsd	xmm42, xmm39, xmm34
	addsd	xmm40, xmm40, xmm41
	addsd	xmm40, xmm40, xmm42

	addsd	xmm43, xmm37, xmm38
	addsd	xmm43, xmm43, xmm39
	divsd	xmm40, xmm40, xmm43

	# Mix with s2 using coeff for cell f (xmm31)
	movsd	xmm44, [rsp+184]		# 1.0
	subsd	xmm44, xmm44, xmm31
	mulsd	xmm44, xmm44, xmm2
	mulsd	xmm45, xmm31, xmm40
	addsd	xmm40, xmm45, xmm44

	# Store left face at [rsp+56 + var*8]
	movsd	[rsp+56+rcx*8], xmm40

	# Check if (right - s2) * (s2 - left) <= 0
	movsd	xmm46, [rsp+rcx*8]			# right face
	movsd	xmm47, [rsp+56+rcx*8]		# left face
	subsd	xmm48, xmm46, xmm2			# right - s2
	subsd	xmm49, xmm2, xmm47			# s2 - left
	mulsd	xmm50, xmm48, xmm49
	movsd	xmm51, [rsp+192]			# 0.0
	cmpsd	xmm50, xmm51
	jnbe	.Lcheck_done
	movsd	[rsp+rcx*8], xmm2			# right = s2
	movsd	[rsp+56+rcx*8], xmm2		# left = s2
.Lcheck_done:

	# Raise density and pressure to at least smalldens/smallpres
	cmp	ecx, 0
	jne	.Lnot_dens
	movsd	xmm51, [rsp+8]		# smalldens
	cmpsd	[rsp+rcx*8], xmm51
	jge	.Ldens_r_ok
	movsd	[rsp+rcx*8], xmm51
.Ldens_r_ok:
	cmpsd	[rsp+56+rcx*8], xmm51
	jge	.Ldens_l_ok
	movsd	[rsp+56+rcx*8], xmm51
.Ldens_l_ok:
	jmp	.Lvar_end
.Lnot_dens:
	cmp	ecx, 4
	jne	.Lvar_end
	movsd	xmm51, [rsp+16]		# smallpres
	cmpsd	[rsp+rcx*8], xmm51
	jge	.Lpres_r_ok
	movsd	[rsp+rcx*8], xmm51
.Lpres_r_ok:
	cmpsd	[rsp+56+rcx*8], xmm51
	jge	.Lpres_l_ok
	movsd	[rsp+56+rcx*8], xmm51
.Lpres_l_ok:
.Lvar_end:
	add	ecx, 1
	cmp	ecx, 7
	jl	.Lvar_loop

	# ============================================================
	# STEP 3: Riemann Solver
	# ============================================================
	# Left state (right face of cell f-1): [rsp + var*8]
	# Right state (left face of cell f): [rsp+56 + var*8]
	# var 0=rho, 1=rho*u, 2=rho*v, 3=rho*w, 4=p, 5=gamma, 6=e

	movsd	xmm0, [rsp+0]		# rhoL
	movsd	xmm1, [rsp+8]		# rhoL*uL
	movsd	xmm2, [rsp+16]		# rhoL*vL
	movsd	xmm3, [rsp+24]		# rhoL*wL
	movsd	xmm4, [rsp+32]		# pL
	movsd	xmm5, [rsp+40]		# gammaL
	movsd	xmm6, [rsp+48]		# eL

	movsd	xmm7, [rsp+56]		# rhoR
	movsd	xmm8, [rsp+64]		# rhoR*uR
	movsd	xmm9, [rsp+72]		# rhoR*vR
	movsd	xmm10, [rsp+80]		# rhoR*wR
	movsd	xmm11, [rsp+88]		# pR
	movsd	xmm12, [rsp+96]		# gammaR
	movsd	xmm13, [rsp+104]		# eR

	# Check min(rhoL, rhoR, pL, pR) < tiny
	movsd	xmm14, xmm0
	cmpsd	xmm14, xmm7
	jge	.Lmin1
	movsd	xmm14, xmm7
.Lmin1:
	cmpsd	xmm14, xmm4
	jge	.Lmin2
	movsd	xmm14, xmm4
.Lmin2:
	cmpsd	xmm14, xmm11
	jge	.Lmin_ok
	movsd	xmm14, xmm11
.Lmin_ok:
	movsd	xmm15, [rsp]		# tiny
	cmpsd	xmm14, xmm15
	jge	.Lnot_tiny

	# Zero flux
	lea	r15, [r14+rax*40]
	movsd	xmm16, [rsp+192]
	movsd	[r15+0], xmm16
	movsd	[r15+8], xmm16
	movsd	[r15+16], xmm16
	movsd	[r15+24], xmm16
	movsd	[r15+32], xmm16
	jmp	.Ldo_viscosity
.Lnot_tiny:

	# Sound speeds: cL = sqrt(gammaL * pL / rhoL)
	movsd	xmm14, xmm5
	mulsd	xmm14, xmm14, xmm4
	divsd	xmm14, xmm14, xmm0
	sqrtsd	xmm14, xmm14

	# cR = sqrt(gammaR * pR / rhoR)
	movsd	xmm15, xmm12
	mulsd	xmm15, xmm15, xmm11
	divsd	xmm15, xmm15, xmm7
	sqrtsd	xmm15, xmm15

	# Velocities
	divsd	xmm16, xmm1, xmm0		# uL
	divsd	xmm17, xmm8, xmm7		# uR

	# Conserved energy: E = 0.5*rho*(u^2+v^2+w^2) + e
	# For left: E_L = 0.5*rhoL*(uL^2+vL^2+wL^2) + eL
	# = 0.5*(rhoL*uL^2 + rhoL*vL^2 + rhoL*wL^2) + eL
	# = 0.5*(rhoL*uL*uL + rhoL*vL*vL + rhoL*wL*wL) + eL
	# = 0.5*(rhoL*uL^2 + (rhoL*vL)*vL + (rhoL*wL)*wL) + eL
	# Let's compute: 0.5*(rhoL*uL*uL + (rhoL*vL)*vL + (rhoL*wL)*wL)
	# rhoL*uL = xmm1, so rhoL*uL^2 = xmm1*uL
	# rhoL*vL = xmm2, so rhoL*vL^2 = xmm2*vL
	# rhoL*wL = xmm3, so rhoL*wL^2 = xmm3*wL

	movsd	xmm18, xmm1
	mulsd	xmm18, xmm18, xmm16		# rhoL*uL^2
	movsd	xmm19, xmm2
	divsd	xmm20, xmm2, xmm0		# vL
	mulsd	xmm19, xmm19, xmm20		# rhoL*vL^2
	movsd	xmm21, xmm3
	divsd	xmm22, xmm3, xmm0		# wL
	mulsd	xmm21, xmm21, xmm22		# rhoL*wL^2
	addsd	xmm18, xmm18, xmm19
	addsd	xmm18, xmm18, xmm21
	movsd	xmm23, [rsp+216]		# 0.5
	mulsd	xmm18, xmm18, xmm23
	addsd	xmm18, xmm18, xmm6		# E_L

	# E_R
	movsd	xmm24, xmm8
	mulsd	xmm24, xmm24, xmm17		# rhoR*uR^2
	movsd	xmm25, xmm9
	divsd	xmm26, xmm9, xmm7		# vR
	mulsd	xmm25, xmm25, xmm26		# rhoR*vR^2
	movsd	xmm27, xmm10
	divsd	xmm28, xmm10, xmm7		# wR
	mulsd	xmm27, xmm27, xmm28		# rhoR*wR^2
	addsd	xmm24, xmm24, xmm25
	addsd	xmm24, xmm24, xmm27
	movsd	xmm29, [rsp+216]		# 0.5
	mulsd	xmm24, xmm24, xmm29
	addsd	xmm24, xmm24, xmm13		# E_R

	# SL = min(uL-cL, uR-cR), SR = max(uL+cL, uR+cR)
	subsd	xmm30, xmm16, xmm14
	addsd	xmm31, xmm16, xmm14
	subsd	xmm32, xmm17, xmm15
	addsd	xmm33, xmm17, xmm15

	movsd	xmm34, xmm30
	cmpsd	xmm34, xmm32
	jge	.Lsl_ok
	movsd	xmm34, xmm32
.Lsl_ok:		# xmm34 = SL
	movsd	xmm35, xmm31
	cmpsd	xmm35, xmm33
	jle	.Lsr_ok
	movsd	xmm35, xmm33
.Lsr_ok:		# xmm35 = SR

	# Physical fluxes
	# FL = (rhoL*uL, rhoL*uL^2+pL, rhoL*vL*uL, rhoL*wL*uL, (EL+pL)*uL)
	movsd	xmm36, xmm1				# FL[0]
	movsd	xmm37, xmm1
	mulsd	xmm37, xmm37, xmm16
	addsd	xmm37, xmm37, xmm4		# FL[1]
	movsd	xmm38, xmm2
	mulsd	xmm38, xmm38, xmm16		# FL[2]
	movsd	xmm39, xmm3
	mulsd	xmm39, xmm39, xmm16		# FL[3]
	addsd	xmm40, xmm18, xmm4
	mulsd	xmm40, xmm40, xmm16		# FL[4]

	# FR = (rhoR*uR, rhoR*uR^2+pR, rhoR*vR*uR, rhoR*wR*uR, (ER+pR)*uR)
	movsd	xmm41, xmm8				# FR[0]
	movsd	xmm42, xmm8
	mulsd	xmm42, xmm42, xmm17
	addsd	xmm42, xmm42, xmm11		# FR[1]
	movsd	xmm43, xmm9
	mulsd	xmm43, xmm43, xmm17		# FR[2]
	movsd	xmm44, xmm10
	mulsd	xmm44, xmm44, xmm17		# FR[3]
	addsd	xmm45, xmm24, xmm11
	mulsd	xmm45, xmm45, xmm17		# FR[4]

	# Check hybrid and shock
	test	r13, r13
	jz	.Lnot_hybrid

	mov	r15, r12			# shock
	lea	r15, [r15+rax*8]
	mov	rbx, [r15]
	cmp	rbx, 0
	jne	.Lhybrid_shock
	lea	r15, [r15+8]
	mov	rbx, [r15]
	cmp	rbx, 0
	jne	.Lhybrid_shock
	jmp	.Lnot_hybrid
.Lhybrid_shock:
	cmpsd	xmm34, [rsp+192]		# SL > 0
	jg	.Luse_left
	cmpsd	xmm35, [rsp+192]		# SR < 0
	jl	.Luse_right

	# Hybrid formula: (SR*FL - SL*FR + SR*SL*(UR - UL)) / (SR - SL)
	subsd	xmm46, xmm35, xmm34		# SR - SL
	lea	r15, [r14+rax*40]

	# Component 0
	mulsd	xmm47, xmm35, xmm36
	mulsd	xmm48, xmm34, xmm41
	subsd	xmm47, xmm47, xmm48
	subsd	xmm49, xmm7, xmm0
	mulsd	xmm49, xmm49, xmm34
	mulsd	xmm49, xmm49, xmm35
	addsd	xmm47, xmm47, xmm49
	divsd	xmm47, xmm47, xmm46
	movsd	[r15+0], xmm47

	# Component 1
	mulsd	xmm47, xmm35, xmm37
	mulsd	xmm48, xmm34, xmm42
	subsd	xmm47, xmm47, xmm48
	subsd	xmm49, xmm8, xmm1
	mulsd	xmm49, xmm49, xmm34
	mulsd	xmm49, xmm49, xmm35
	addsd	xmm47, xmm47, xmm49
	divsd	xmm47, xmm47, xmm46
	movsd	[r15+8], xmm47

	# Component 2
	mulsd	xmm47, xmm35, xmm38
	mulsd	xmm48, xmm34, xmm43
	subsd	xmm47, xmm47, xmm48
	subsd	xmm49, xmm9, xmm2
	mulsd	xmm49, xmm49, xmm34
	mulsd	xmm49, xmm49, xmm35
	addsd	xmm47, xmm47, xmm49
	divsd	xmm47, xmm47, xmm46
	movsd	[r15+16], xmm47

	# Component 3
	mulsd	xmm47, xmm35, xmm39
	mulsd	xmm48, xmm34, xmm44
	subsd	xmm47, xmm47, xmm48
	subsd	xmm49, xmm10, xmm3
	mulsd	xmm49, xmm49, xmm34
	mulsd	xmm49, xmm49, xmm35
	addsd	xmm47, xmm47, xmm49
	divsd	xmm47, xmm47, xmm46
	movsd	[r15+24], xmm47

	# Component 4
	mulsd	xmm47, xmm35, xmm40
	mulsd	xmm48, xmm34, xmm45
	subsd	xmm47, xmm47, xmm48
	subsd	xmm49, xmm24, xmm18
	mulsd	xmm49, xmm49, xmm34
	mulsd	xmm49, xmm49, xmm35
	addsd	xmm47, xmm47, xmm49
	divsd	xmm47, xmm47, xmm46
	movsd	[r15+32], xmm47
	jmp	.Ldo_viscosity

.Lnot_hybrid:
	cmpsd	xmm34, [rsp+192]		# SL >= 0
	jge	.Luse_left
	cmpsd	xmm35, [rsp+192]		# SR < 0
	jl	.Luse_right

	# HLLC
	mulsd	xmm46, xmm0, xmm34
	subsd	xmm46, xmm46, xmm1		# mL = rhoL*SL - rhoL*uL
	mulsd	xmm47, xmm7, xmm35
	subsd	xmm47, xmm47, xmm8		# mR = rhoR*SR - rhoR*uR

	mulsd	xmm48, xmm47, xmm17
	mulsd	xmm49, xmm46, xmm16
	subsd	xmm48, xmm48, xmm49
	addsd	xmm48, xmm48, xmm4
	subsd	xmm48, xmm48, xmm11
	subsd	xmm50, xmm47, xmm46
	divsd	xmm48, xmm48, xmm50		# qs

	subsd	xmm50, xmm48, xmm16
	mulsd	xmm50, xmm46, xmm50
	addsd	xmm50, xmm50, xmm4		# ps

	cmpsd	xmm48, [rsp+192]		# qs >= 0
	jge	.Lhllc_left

	# Right side, S = SR
	movsd	xmm51, xmm35		# S
	movsd	xmm52, xmm17		# u
	movsd	xmm53, xmm7		# rho
	movsd	xmm54, xmm8		# rho*u
	movsd	xmm55, xmm9		# rho*v
	movsd	xmm56, xmm10		# rho*w
	movsd	xmm57, xmm24		# E
	movsd	xmm58, xmm11		# p
	movsd	xmm59, xmm42		# phys_flux[1]
	movsd	xmm60, xmm43		# phys_flux[2]
	movsd	xmm61, xmm44		# phys_flux[3]
	movsd	xmm62, xmm45		# phys_flux[4]
	movsd	xmm63, xmm41		# phys_flux[0]
	jmp	.Lhllc_compute
.Lhllc_left:
	movsd	xmm51, xmm34		# S = SL
	movsd	xmm52, xmm16		# u = uL
	movsd	xmm53, xmm0		# rho
	movsd	xmm54, xmm1		# rho*u
	movsd	xmm55, xmm2		# rho*v
	movsd	xmm56, xmm3		# rho*w
	movsd	xmm57, xmm18		# E
	movsd	xmm58, xmm4		# p
	movsd	xmm59, xmm37		# phys_flux[1]
	movsd	xmm60, xmm38		# phys_flux[2]
	movsd	xmm61, xmm39		# phys_flux[3]
	movsd	xmm62, xmm40		# phys_flux[4]
	movsd	xmm63, xmm36		# phys_flux[0]
.Lhllc_compute:
	subsd	xmm64, xmm51, xmm52		# k = S - u
	subsd	xmm65, xmm51, xmm48		# d = S - qs

	divsd	xmm66, xmm53, xmm65
	mulsd	xmm66, xmm66, xmm64		# rho*
	mulsd	xmm67, xmm66, xmm48		# rho*u*
	divsd	xmm68, xmm55, xmm65
	mulsd	xmm68, xmm68, xmm64		# rho*v*
	divsd	xmm69, xmm56, xmm65
	mulsd	xmm69, xmm69, xmm64		# rho*w*
	mulsd	xmm70, xmm57, xmm64
	mulsd	xmm71, xmm50, xmm48
	mulsd	xmm72, xmm58, xmm52
	addsd	xmm70, xmm70, xmm71
	subsd	xmm70, xmm70, xmm72
	divsd	xmm70, xmm70, xmm65		# E*

	lea	r15, [r14+rax*40]

	# Component 0: flux0 = phys0 + S*(rho* - rho)
	subsd	xmm73, xmm66, xmm53
	mulsd	xmm73, xmm73, xmm51
	addsd	xmm73, xmm73, xmm63
	movsd	[r15+0], xmm73

	# Component 1
	subsd	xmm73, xmm67, xmm54
	mulsd	xmm73, xmm73, xmm51
	addsd	xmm73, xmm73, xmm59
	movsd	[r15+8], xmm73

	# Component 2
	subsd	xmm73, xmm68, xmm55
	mulsd	xmm73, xmm73, xmm51
	addsd	xmm73, xmm73, xmm60
	movsd	[r15+16], xmm73

	# Component 3
	subsd	xmm73, xmm69, xmm56
	mulsd	xmm73, xmm73, xmm51
	addsd	xmm73, xmm73, xmm61
	movsd	[r15+24], xmm73

	# Component 4
	subsd	xmm73, xmm70, xmm57
	mulsd	xmm73, xmm73, xmm51
	addsd	xmm73, xmm73, xmm62
	movsd	[r15+32], xmm73
	jmp	.Ldo_viscosity

.Luse_left:
	lea	r15, [r14+rax*40]
	movsd	[r15+0], xmm36
	movsd	[r15+8], xmm37
	movsd	[r15+16], xmm38
	movsd	[r15+24], xmm39
	movsd	[r15+32], xmm40
	jmp	.Ldo_viscosity

.Luse_right:
	lea	r15, [r14+rax*40]
	movsd	[r15+0], xmm41
	movsd	[r15+8], xmm42
	movsd	[r15+16], xmm43
	movsd	[r15+24], xmm44
	movsd	[r15+32], xmm45
	jmp	.Ldo_viscosity

.Ldo_viscosity:
	# STEP 4: Viscosity
	movsd	xmm0, [rsp+24]			# cvisc
	cmpsd	xmm0, [rsp+192]
	jbe	.Lno_visc

	mov	rbx, r11				# q
	mov	r15, rax
	imul	r15, r15, 56
	# Cell f-1 is at offset 112 from 56f (since cell i is at 56*(i+3), cell f-1 is at 56*(f+2) = 56f+112)
	add	r15, 112
	# u_A = u(f-1) at offset 8
	movsd	xmm1, [rbx+r15+8]
	# Cell f is at offset 168
	movsd	xmm2, [rbx+r15+56]		# u_B = u(f)
	subsd	xmm3, xmm1, xmm2
	cmpsd	xmm3, [rsp+192]
	jbe	.Lnu_zero
	jmp	.Lnu_done
.Lnu_zero:
	movsd	xmm3, [rsp+192]
.Lnu_done:
	mulsd	xmm3, xmm3, xmm0			# nu

	# Load cell A (f-1) conserved values
	movsd	xmm5, [rbx+r15]		# rho_A
	movsd	xmm6, [rbx+r15+8]		# rho_A*u_A
	movsd	xmm7, [rbx+r15+16]	# rho_A*v_A
	movsd	xmm8, [rbx+r15+24]	# rho_A*w_A
	movsd	xmm9, [rbx+r15+48]	# e_A

	# Load cell B (f) conserved values
	lea	r15, [r15+56]
	movsd	xmm10, [rbx+r15]		# rho_B
	movsd	xmm11, [rbx+r15+8]	# rho_B*u_B
	movsd	xmm12, [rbx+r15+16]	# rho_B*v_B
	movsd	xmm13, [rbx+r15+24]	# rho_B*w_B
	movsd	xmm14, [rbx+r15+48]	# e_B

	# E_A = 0.5*rho_A*(uA^2+vA^2+wA^2) + e_A
	divsd	xmm15, xmm6, xmm5		# uA
	mulsd	xmm15, xmm15, xmm6		# rho_A*uA^2
	divsd	xmm16, xmm7, xmm5		# vA
	mulsd	xmm16, xmm16, xmm7		# rho_A*vA^2
	divsd	xmm17, xmm8, xmm5		# wA
	mulsd	xmm17, xmm17, xmm8		# rho_A*wA^2
	addsd	xmm15, xmm15, xmm16
	addsd	xmm15, xmm15, xmm17
	movsd	xmm18, [rsp+216]		# 0.5
	mulsd	xmm15, xmm15, xmm18
	addsd	xmm15, xmm15, xmm9		# E_A

	# E_B
	divsd	xmm16, xmm11, xmm10	# uB
	mulsd	xmm16, xmm16, xmm11	# rho_B*uB^2
	divsd	xmm17, xmm12, xmm10	# vB
	mulsd	xmm17, xmm17, xmm12	# rho_B*vB^2
	divsd	xmm18, xmm13, xmm10	# wB
	mulsd	xmm18, xmm18, xmm13	# rho_B*wB^2
	addsd	xmm16, xmm16, xmm17
	addsd	xmm16, xmm16, xmm18
	movsd	xmm17, [rsp+216]		# 0.5
	mulsd	xmm16, xmm16, xmm17
	addsd	xmm16, xmm16, xmm14		# E_B

	lea	r15, [r14+rax*40]
	subsd	xmm17, xmm5, xmm10
	mulsd	xmm17, xmm17, xmm3
	addsd	[r15+0], [r15+0], xmm17

	subsd	xmm17, xmm6, xmm11
	mulsd	xmm17, xmm17, xmm3
	addsd	[r15+8], [r15+8], xmm17

	subsd	xmm17, xmm7, xmm12
	mulsd	xmm17, xmm17, xmm3
	addsd	[r15+16], [r15+16], xmm17

	subsd	xmm17, xmm8, xmm13
	mulsd	xmm17, xmm17, xmm3
	addsd	[r15+24], [r15+24], xmm17

	subsd	xmm17, xmm15, xmm16
	mulsd	xmm17, xmm17, xmm3
	addsd	[r15+32], [r15+32], xmm17

.Lno_visc:
	add	rax, 1
	jmp	.Lface_loop

.Lface_done:
	add	rsp, 160
	add	rsp, 32
	pop	rax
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
.L_1e36:
	.double	1e-36
.L_1e99:
	.double	1e-99
.L_0p85:
	.double	0.85
.L_0p10:
	.double	0.10
.L_0p75:
	.double	0.75
.L_0p50:
	.double	0.50
.L_0p1:
	.double	0.1
.L_0p3:
	.double	0.3
.L_0p6:
	.double	0.6
.L_1.0:
	.double	1.0
.L_0.0:
	.double	0.0
.L_13_12:
	.double	1.0833333333333333
.L_0p25:
	.double	0.25
.L_0p5:
	.double	0.5
.L_2.0:
	.double	2.0
.L_3.0:
	.double	3.0
.L_4.0:
	.double	4.0
.L_5.0:
	.double	5.0
.L_6.0:
	.double	6.0
.L_7.0:
	.double	7.0
.L_11.0:
	.double	11.0
.L_signmask:
	.quad	0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
.L_signbit:
	.quad	0x8000000000000000, 0x8000000000000000
	.section .note.GNU-stack,"",@progbits
