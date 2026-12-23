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

	# Save arguments to callee-saved registers
	mov	r10, rdi		# n
	mov	r11, rsi		# q
	mov	r12, rdx		# shock
	mov	r13, rcx		# hybrid
	# r8 = tiny, r9 = smalldens are already in registers
	# smallpres is 7th arg: [rbp+8]
	# cvisc is 8th arg: [rbp+16]
	# flux is 9th arg: [rbp+24]

	sub	rsp, 256		# local space

	# Save constants to local memory
	# [rsp+0] = tiny
	# [rsp+8] = smalldens
	# [rsp+16] = smallpres
	# [rsp+24] = cvisc
	# [rsp+32] = 1e-36
	# [rsp+40] = 1e-99
	# [rsp+48] = 0.85
	# [rsp+56] = 0.10
	# [rsp+64] = 0.75
	# [rsp+72] = 0.50
	# [rsp+80] = 0.1
	# [rsp+88] = 0.3
	# [rsp+96] = 0.6
	# [rsp+104] = 1.0
	# [rsp+112] = 0.0
	# [rsp+120] = 13/12
	# [rsp+128] = 0.25
	# [rsp+136] = 0.5

	movsd	[rsp+0], xmm0		# tiny
	movsd	[rsp+8], xmm1		# smalldens
	movsd	[rsp+16], xmm2		# smallpres (will be loaded from stack)
	movsd	[rsp+24], xmm3		# cvisc (will be loaded from stack)

	# Actually let me reload from original stack positions
	# After push rbp and 10 pushes, the original stack args are at:
	# [rbp+8] = smallpres, [rbp+16] = cvisc, [rbp+24] = flux
	movsd	xmm0, [rbp+8]		# smallpres
	movsd	xmm1, [rbp+16]		# cvisc
	mov	r14, [rbp+24]		# flux pointer

	# Store them
	movsd	[rsp+16], xmm0		# smallpres
	movsd	[rsp+24], xmm1		# cvisc

	# Load tiny and smalldens from original r8, r9
	# r8 had tiny, r9 had smalldens
	# But we may have clobbered them, let me reload
	# Actually r8 and r9 still hold their values
	movsd	[rsp+0], [r8]		# tiny
	movsd	[rsp+8], [r9]		# smalldens

	# Constants
	movsd	[rsp+32], xmm0
	movsd	[rsp+40], xmm1
	movsd	xmm0, [rip+.L_1e36]
	movsd	[rsp+32], xmm0
	movsd	xmm0, [rip+.L_1e99]
	movsd	[rsp+40], xmm0
	movsd	xmm0, [rip+.L_0p85]
	movsd	[rsp+48], xmm0
	movsd	xmm0, [rip+.L_0p10]
	movsd	[rsp+56], xmm0
	movsd	xmm0, [rip+.L_0p75]
	movsd	[rsp+64], xmm0
	movsd	xmm0, [rip+.L_0p50]
	movsd	[rsp+72], xmm0
	movsd	xmm0, [rip+.L_0p1]
	movsd	[rsp+80], xmm0
	movsd	xmm0, [rip+.L_0p3]
	movsd	[rsp+88], xmm0
	movsd	xmm0, [rip+.L_0p6]
	movsd	[rsp+96], xmm0
	movsd	xmm0, [rip+.L_1.0]
	movsd	[rsp+104], xmm0
	movsd	xmm0, [rip+.L_0.0]
	movsd	[rsp+112], xmm0
	movsd	xmm0, [rip+.L_13_12]
	movsd	[rsp+120], xmm0
	movsd	xmm0, [rip+.L_0p25]
	movsd	[rsp+128], xmm0
	movsd	xmm0, [rip+.L_0p5]
	movsd	[rsp+136], xmm0

	# Face loop: f = 0 to n
	mov	rax, 0
.Lface_loop:
	cmp	rax, r10
	jg	.Lface_done

	# f = rax
	# Compute base offset for cell access
	# Cell i is at q + 56*(i+3)
	# We'll compute 56*f and use offsets from there

	mov	rbx, r11		# q

	# ============================================================
	# STEP 1: Flattening
	# ============================================================

	# For cell c = f-1 (right face of cell f-1):
	# Need p(f), p(f-2), p(f+1), p(f-3), gamma(f-1), p(f-1), u(f), u(f-1)
	#
	# p(i) = q + 56*(i+3) + 32
	# p(f)   = q + 56*(f+3) + 32 = q + 56f + 200
	# p(f-2) = q + 56*(f+1) + 32 = q + 56f + 88
	# p(f+1) = q + 56*(f+4) + 32 = q + 56f + 256
	# p(f-3) = q + 56*f + 32 = q + 56f + 32
	# gamma(f-1) = q + 56*(f+2) + 40 = q + 56f + 152
	# p(f-1) = q + 56*(f+2) + 32 = q + 56f + 144
	# u(f)   = q + 56*(f+3) + 8 = q + 56f + 176
	# u(f-1) = q + 56*(f+2) + 8 = q + 56f + 120

	mov	r15, rax
	imul	r15, r15, 56		# 56*f

	# p(f)
	movsd	xmm0, [rbx+r15+200]
	# p(f-2)
	movsd	xmm1, [rbx+r15+88]
	subsd	xmm2, xmm0, xmm1
	movsd	xmm3, xmm2
	andpd	xmm3, [rip+.L_signmask]
	andpd	xmm2, [rip+.L_signbit]
	cmpsd	xmm2, xmm3
	jle	.Ld1_ok
	movsd	xmm2, xmm3
.Ld1_ok:
	# xmm2 = d1 = |p(f) - p(f-2)|

	# p(f+1)
	movsd	xmm3, [rbx+r15+256]
	# p(f-3)
	movsd	xmm4, [rbx+r15+32]
	subsd	xmm5, xmm3, xmm4
	movsd	xmm6, xmm5
	andpd	xmm6, [rip+.L_signmask]
	andpd	xmm5, [rip+.L_signbit]
	cmpsd	xmm5, xmm6
	jle	.Lbd1_ok
	movsd	xmm5, xmm6
.Lbd1_ok:
	# Clamp to at least 1e-99
	movsd	xmm7, [rsp+40]		# 1e-99
	cmpsd	xmm5, xmm7
	jge	.Lbd1_max
	movsd	xmm5, xmm7
.Lbd1_max:
	# b1 = d1 / bdenom1
	divsd	xmm8, xmm2, xmm5		# b1

	# z1 = d1 / (gamma(f-1) * p(f-1))
	movsd	xmm9, [rbx+r15+152]		# gamma(f-1)
	movsd	xmm10, [rbx+r15+144]		# p(f-1)
	mulsd	xmm9, xmm9, xmm10
	divsd	xmm10, xmm2, xmm9		# z1

	# Check u(f) < u(f-1)
	movsd	xmm11, [rbx+r15+176]		# u(f)
	movsd	xmm12, [rbx+r15+120]		# u(f-1)
	ucomisd	xmm11, xmm12
	jnb	.Lf1_flat_no

	# coeff = max(clamp((0.85-b)/0.1, 0, 1), cap((0.75-z)/0.5, 1)), capped at 1
	movsd	xmm13, [rsp+48]		# 0.85
	subsd	xmm13, xmm13, xmm8		# 0.85 - b1
	movsd	xmm14, [rsp+56]		# 0.10
	divsd	xmm13, xmm13, xmm14		# (0.85-b1)/0.10
	# Clamp to [0,1]
	movsd	xmm15, [rsp+112]		# 0.0
	cmpsd	xmm13, xmm15
	jbe	.Lcl_lo1
	jmp	.Lcl_done1
.Lcl_lo1:
	movsd	xmm13, xmm15
.Lcl_done1:
	movsd	xmm15, [rsp+104]		# 1.0
	cmpsd	xmm13, xmm15
	jbe	.Lcl_hi1
	movsd	xmm13, xmm15
.Lcl_hi1:

	movsd	xmm16, [rsp+64]		# 0.75
	subsd	xmm16, xmm16, xmm10		# 0.75 - z1
	movsd	xmm17, [rsp+72]		# 0.50
	divsd	xmm16, xmm16, xmm17		# (0.75-z1)/0.50
	cmpsd	xmm16, [rsp+104]
	jbe	.Lz_ok1
	movsd	xmm16, [rsp+104]
.Lz_ok1:

	# max(xmm13, xmm16), cap at 1
	cmpsd	xmm13, xmm16
	jge	.Lmax1_done
	movsd	xmm13, xmm16
.Lmax1_done:
	cmpsd	xmm13, [rsp+104]
	jbe	.Lcoeff1_done
	movsd	xmm13, [rsp+104]
.Lcoeff1_done:
	jmp	.Lset_coeff1
.Lf1_flat_no:
	movsd	xmm13, [rsp+104]		# 1.0
.Lset_coeff1:
	# xmm13 = coeff for cell f-1

	# For cell c = f (left face of cell f):
	# Need p(f+1), p(f-1), p(f+2), p(f-2), gamma(f), p(f), u(f+1), u(f)
	# p(f+1) = q + 56f + 256
	# p(f-1) = q + 56f + 144
	# p(f+2) = q + 56*(f+5) + 32 = q + 56f + 312
	# p(f-2) = q + 56f + 88
	# gamma(f) = q + 56*(f+3) + 40 = q + 56f + 208
	# p(f) = q + 56f + 200
	# u(f+1) = q + 56*(f+4) + 8 = q + 56f + 232
	# u(f) = q + 56f + 176

	movsd	xmm18, [rbx+r15+256]		# p(f+1)
	movsd	xmm19, [rbx+r15+144]		# p(f-1)
	subsd	xmm20, xmm18, xmm19
	movsd	xmm21, xmm20
	andpd	xmm21, [rip+.L_signmask]
	andpd	xmm20, [rip+.L_signbit]
	cmpsd	xmm20, xmm21
	jle	.Ld2_ok
	movsd	xmm20, xmm21
.Ld2_ok:
	# xmm20 = d2

	movsd	xmm21, [rbx+r15+312]		# p(f+2)
	movsd	xmm22, [rbx+r15+88]		# p(f-2)
	subsd	xmm23, xmm21, xmm22
	movsd	xmm24, xmm23
	andpd	xmm24, [rip+.L_signmask]
	andpd	xmm23, [rip+.L_signbit]
	cmpsd	xmm23, xmm24
	jle	.Lbd2_ok
	movsd	xmm23, xmm24
.Lbd2_ok:
	movsd	xmm25, [rsp+40]		# 1e-99
	cmpsd	xmm23, xmm25
	jge	.Lbd2_max
	movsd	xmm23, xmm25
.Lbd2_max:
	divsd	xmm26, xmm20, xmm23		# b2

	movsd	xmm27, [rbx+r15+208]		# gamma(f)
	movsd	xmm28, [rbx+r15+200]		# p(f)
	mulsd	xmm27, xmm27, xmm28
	divsd	xmm28, xmm20, xmm27		# z2

	movsd	xmm29, [rbx+r15+232]		# u(f+1)
	movsd	xmm30, [rbx+r15+176]		# u(f)
	ucomisd	xmm29, xmm30
	jnb	.Lf_flat_no

	movsd	xmm31, [rsp+48]		# 0.85
	subsd	xmm31, xmm31, xmm26		# 0.85 - b2
	movsd	xmm32, [rsp+56]		# 0.10
	divsd	xmm31, xmm31, xmm32
	movsd	xmm33, [rsp+112]		# 0.0
	cmpsd	xmm31, xmm33
	jbe	.Lcl_lo2
	jmp	.Lcl_done2
.Lcl_lo2:
	movsd	xmm31, xmm33
.Lcl_done2:
	movsd	xmm33, [rsp+104]		# 1.0
	cmpsd	xmm31, xmm33
	jbe	.Lcl_hi2
	movsd	xmm31, xmm33
.Lcl_hi2:

	movsd	xmm34, [rsp+64]		# 0.75
	subsd	xmm34, xmm34, xmm28		# 0.75 - z2
	movsd	xmm35, [rsp+72]		# 0.50
	divsd	xmm34, xmm34, xmm35
	cmpsd	xmm34, [rsp+104]
	jbe	.Lz_ok2
	movsd	xmm34, [rsp+104]
.Lz_ok2:

	cmpsd	xmm31, xmm34
	jge	.Lmax2_done
	movsd	xmm31, xmm34
.Lmax2_done:
	cmpsd	xmm31, [rsp+104]
	jbe	.Lcoeff2_done
	movsd	xmm31, [rsp+104]
.Lcoeff2_done:
	jmp	.Lset_coeff2
.Lf_flat_no:
	movsd	xmm31, [rsp+104]		# 1.0
.Lset_coeff2:
	# xmm31 = coeff for cell f

	# ============================================================
	# STEP 2: Reconstruction
	# ============================================================
	# For each variable (0..6), compute right face of cell f-1 and left face of cell f
	# Store in local arrays:
	# Right face: [rsp+160 + var*8]
	# Left face:  [rsp+160 + 56 + var*8]

	mov	ecx, 0
.Lvar_loop:
	# ecx = variable index

	# Right face of cell f-1:
	# s0 = cell f-3, s1 = cell f-2, s2 = cell f-1, s3 = cell f, s4 = cell f+1
	# s0 at q + 56f + var*8
	# s1 at q + 56f + 56 + var*8
	# s2 at q + 56f + 112 + var*8
	# s3 at q + 56f + 168 + var*8
	# s4 at q + 56f + 224 + var*8

	mov	r15, rax
	imul	r15, r15, 56

	movsd	xmm0, [rbx+r15+rcx*8]		# s0
	movsd	xmm1, [rbx+r15+56+rcx*8]		# s1
	movsd	xmm2, [rbx+r15+112+rcx*8]	# s2
	movsd	xmm3, [rbx+r15+168+rcx*8]	# s3
	movsd	xmm4, [rbx+r15+224+rcx*8]	# s4

	# b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
	movsd	xmm5, [rsp+104]		# 1.0 (placeholder, will use 2.0)
	movsd	xmm5, [rip+.L_2.0]
	mulsd	xmm5, xmm5, xmm1
	subsd	xmm5, xmm0, xmm5
	addsd	xmm5, xmm5, xmm2
	mulsd	xmm5, xmm5, xmm5
	movsd	xmm6, [rsp+120]		# 13/12
	mulsd	xmm6, xmm6, xmm5

	movsd	xmm7, [rip+.L_4.0]
	mulsd	xmm7, xmm7, xmm1
	subsd	xmm7, xmm0, xmm7
	movsd	xmm8, [rip+.L_3.0]
	mulsd	xmm8, xmm8, xmm2
	addsd	xmm7, xmm7, xmm8
	mulsd	xmm7, xmm7, xmm7
	movsd	xmm9, [rsp+128]		# 0.25
	mulsd	xmm9, xmm9, xmm7
	addsd	xmm5, xmm6, xmm9		# b1

	# b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
	movsd	xmm10, [rip+.L_2.0]
	mulsd	xmm10, xmm10, xmm2
	subsd	xmm10, xmm1, xmm10
	addsd	xmm10, xmm10, xmm3
	mulsd	xmm10, xmm10, xmm10
	movsd	xmm11, [rsp+120]
	mulsd	xmm11, xmm11, xmm10
	subsd	xmm12, xmm1, xmm3
	mulsd	xmm12, xmm12, xmm12
	movsd	xmm13, [rsp+128]
	mulsd	xmm13, xmm13, xmm12
	addsd	xmm10, xmm11, xmm13		# b2

	# b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
	movsd	xmm14, [rip+.L_2.0]
	mulsd	xmm14, xmm14, xmm3
	subsd	xmm14, xmm2, xmm14
	addsd	xmm14, xmm14, xmm4
	mulsd	xmm14, xmm14, xmm14
	movsd	xmm15, [rsp+120]
	mulsd	xmm15, xmm15, xmm14
	movsd	xmm16, [rip+.L_3.0]
	mulsd	xmm16, xmm16, xmm2
	movsd	xmm17, [rip+.L_4.0]
	mulsd	xmm17, xmm17, xmm3
	subsd	xmm16, xmm16, xmm17
	addsd	xmm16, xmm16, xmm4
	mulsd	xmm16, xmm16, xmm16
	movsd	xmm18, [rsp+128]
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
	movsd	xmm21, [rsp+32]		# 1e-36
	addsd	xmm22, xmm5, xmm21
	divsd	xmm22, xmm19, xmm22
	movsd	xmm23, [rsp+104]		# 1.0
	addsd	xmm23, xmm23, xmm22		# c1

	addsd	xmm24, xmm10, xmm21
	divsd	xmm24, xmm19, xmm24
	addsd	xmm24, [rsp+104], xmm24		# c2

	addsd	xmm25, xmm14, xmm21
	divsd	xmm25, xmm19, xmm25
	addsd	xmm25, [rsp+104], xmm25		# c3

	# Right face values:
	# r1 = (2*s0 - 7*s1 + 11*s2)/6
	movsd	xmm26, [rip+.L_2.0]
	mulsd	xmm26, xmm26, xmm0
	movsd	xmm27, [rip+.L_7.0]
	mulsd	xmm27, xmm27, xmm1
	subsd	xmm26, xmm26, xmm27
	movsd	xmm28, [rip+.L_11.0]
	mulsd	xmm28, xmm28, xmm2
	addsd	xmm26, xmm26, xmm28
	movsd	xmm29, [rip+.L_6.0]
	divsd	xmm26, xmm26, xmm29		# r1

	# r2 = (-s1 + 5*s2 + 2*s3)/6
	movsd	xmm30, xmm1
	andpd	xmm30, [rip+.L_signbit]
	movsd	xmm31, [rip+.L_5.0]
	mulsd	xmm31, xmm31, xmm2
	addsd	xmm30, xmm30, xmm31
	movsd	xmm32, [rip+.L_2.0]
	mulsd	xmm32, xmm32, xmm3
	addsd	xmm30, xmm30, xmm32
	divsd	xmm30, xmm30, xmm29		# r2

	# r3 = (2*s2 + 5*s3 - s4)/6
	movsd	xmm33, [rip+.L_2.0]
	mulsd	xmm33, xmm33, xmm2
	movsd	xmm34, [rip+.L_5.0]
	mulsd	xmm34, xmm34, xmm3
	addsd	xmm33, xmm33, xmm34
	subsd	xmm33, xmm33, xmm4
	divsd	xmm33, xmm33, xmm29		# r3

	# Weights: 0.1*c1, 0.6*c2, 0.3*c3
	movsd	xmm35, [rsp+80]		# 0.1
	mulsd	xmm35, xmm35, xmm23
	movsd	xmm36, [rsp+96]		# 0.6
	mulsd	xmm36, xmm36, xmm24
	movsd	xmm37, [rsp+88]		# 0.3
	mulsd	xmm37, xmm37, xmm25

	mulsd	xmm38, xmm35, xmm26
	mulsd	xmm39, xmm36, xmm30
	mulsd	xmm40, xmm37, xmm33
	addsd	xmm38, xmm38, xmm39
	addsd	xmm38, xmm38, xmm40

	addsd	xmm41, xmm35, xmm36
	addsd	xmm41, xmm41, xmm37
	divsd	xmm38, xmm38, xmm41		# reconstructed right face

	# Mix with s2 using coeff for cell f-1 (xmm13)
	movsd	xmm42, [rsp+104]		# 1.0
	subsd	xmm42, xmm42, xmm13		# 1 - coeff
	mulsd	xmm42, xmm42, xmm2		# (1-coeff)*s2
	mulsd	xmm43, xmm13, xmm38		# coeff * rec_val
	addsd	xmm38, xmm43, xmm42		# mixed right face

	# Store right face
	movsd	[rsp+160+rcx*8], xmm38

	# Left face of cell f:
	# s0 = cell f-2, s1 = cell f-1, s2 = cell f, s3 = cell f+1, s4 = cell f+2
	# s0 at q + 56f + 56 + var*8
	# s1 at q + 56f + 112 + var*8
	# s2 at q + 56f + 168 + var*8
	# s3 at q + 56f + 224 + var*8
	# s4 at q + 56f + 280 + var*8

	movsd	xmm0, [rbx+r15+56+rcx*8]		# s0
	movsd	xmm1, [rbx+r15+112+rcx*8]		# s1
	movsd	xmm2, [rbx+r15+168+rcx*8]		# s2
	movsd	xmm3, [rbx+r15+224+rcx*8]		# s3
	movsd	xmm4, [rbx+r15+280+rcx*8]		# s4

	# b1_l
	movsd	xmm5, [rip+.L_2.0]
	mulsd	xmm5, xmm5, xmm1
	subsd	xmm5, xmm0, xmm5
	addsd	xmm5, xmm5, xmm2
	mulsd	xmm5, xmm5, xmm5
	movsd	xmm6, [rsp+120]
	mulsd	xmm6, xmm6, xmm5
	movsd	xmm7, [rip+.L_4.0]
	mulsd	xmm7, xmm7, xmm1
	subsd	xmm7, xmm0, xmm7
	movsd	xmm8, [rip+.L_3.0]
	mulsd	xmm8, xmm8, xmm2
	addsd	xmm7, xmm7, xmm8
	mulsd	xmm7, xmm7, xmm7
	movsd	xmm9, [rsp+128]
	mulsd	xmm9, xmm9, xmm7
	addsd	xmm5, xmm6, xmm9

	# b2_l
	movsd	xmm10, [rip+.L_2.0]
	mulsd	xmm10, xmm10, xmm2
	subsd	xmm10, xmm1, xmm10
	addsd	xmm10, xmm10, xmm3
	mulsd	xmm10, xmm10, xmm10
	movsd	xmm11, [rsp+120]
	mulsd	xmm11, xmm11, xmm10
	subsd	xmm12, xmm1, xmm3
	mulsd	xmm12, xmm12, xmm12
	movsd	xmm13, [rsp+128]
	mulsd	xmm13, xmm13, xmm12
	addsd	xmm10, xmm11, xmm13

	# b3_l
	movsd	xmm14, [rip+.L_2.0]
	mulsd	xmm14, xmm14, xmm3
	subsd	xmm14, xmm2, xmm14
	addsd	xmm14, xmm14, xmm4
	mulsd	xmm14, xmm14, xmm14
	movsd	xmm15, [rsp+120]
	mulsd	xmm15, xmm15, xmm14
	movsd	xmm16, [rip+.L_3.0]
	mulsd	xmm16, xmm16, xmm2
	movsd	xmm17, [rip+.L_4.0]
	mulsd	xmm17, xmm17, xmm3
	subsd	xmm16, xmm16, xmm17
	addsd	xmm16, xmm16, xmm4
	mulsd	xmm16, xmm16, xmm16
	movsd	xmm18, [rsp+128]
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

	movsd	xmm21, [rsp+32]
	addsd	xmm22, xmm5, xmm21
	divsd	xmm22, xmm19, xmm22
	movsd	xmm23, [rsp+104]
	addsd	xmm23, xmm23, xmm22

	addsd	xmm24, xmm10, xmm21
	divsd	xmm24, xmm19, xmm24
	addsd	xmm24, [rsp+104], xmm24

	addsd	xmm25, xmm14, xmm21
	divsd	xmm25, xmm19, xmm25
	addsd	xmm25, [rsp+104], xmm25

	# Left face values:
	# l1 = (-s0 + 5*s1 + 2*s2)/6
	movsd	xmm26, xmm0
	andpd	xmm26, [rip+.L_signbit]
	movsd	xmm27, [rip+.L_5.0]
	mulsd	xmm27, xmm27, xmm1
	addsd	xmm26, xmm26, xmm27
	movsd	xmm28, [rip+.L_2.0]
	mulsd	xmm28, xmm28, xmm2
	addsd	xmm26, xmm26, xmm28
	movsd	xmm29, [rip+.L_6.0]
	divsd	xmm26, xmm26, xmm29

	# l2 = (2*s1 + 5*s2 - s3)/6
	movsd	xmm30, [rip+.L_2.0]
	mulsd	xmm30, xmm30, xmm1
	movsd	xmm31, [rip+.L_5.0]
	mulsd	xmm31, xmm31, xmm2
	addsd	xmm30, xmm30, xmm31
	subsd	xmm30, xmm30, xmm3
	divsd	xmm30, xmm30, xmm29

	# l3 = (11*s2 - 7*s3 + 2*s4)/6
	movsd	xmm33, [rip+.L_11.0]
	mulsd	xmm33, xmm33, xmm2
	movsd	xmm34, [rip+.L_7.0]
	mulsd	xmm34, xmm34, xmm3
	subsd	xmm33, xmm33, xmm34
	movsd	xmm35, [rip+.L_2.0]
	mulsd	xmm35, xmm35, xmm4
	addsd	xmm33, xmm33, xmm35
	divsd	xmm33, xmm33, xmm29

	# Weights: 0.3*c1, 0.6*c2, 0.1*c3
	movsd	xmm36, [rsp+88]		# 0.3
	mulsd	xmm36, xmm36, xmm23
	movsd	xmm37, [rsp+96]		# 0.6
	mulsd	xmm37, xmm37, xmm24
	movsd	xmm38, [rsp+80]		# 0.1
	mulsd	xmm38, xmm38, xmm25

	mulsd	xmm39, xmm36, xmm26
	mulsd	xmm40, xmm37, xmm30
	mulsd	xmm41, xmm38, xmm33
	addsd	xmm39, xmm39, xmm40
	addsd	xmm39, xmm39, xmm41

	addsd	xmm42, xmm36, xmm37
	addsd	xmm42, xmm42, xmm38
	divsd	xmm39, xmm39, xmm42

	# Mix with s2 using coeff for cell f (xmm31)
	movsd	xmm43, [rsp+104]
	subsd	xmm43, xmm43, xmm31
	mulsd	xmm43, xmm43, xmm2
	mulsd	xmm44, xmm31, xmm39
	addsd	xmm39, xmm44, xmm43

	# Store left face
	movsd	[rsp+216+rcx*8], xmm39

	# Check if (right - s2) * (s2 - left) <= 0
	movsd	xmm45, [rsp+160+rcx*8]		# right face
	movsd	xmm46, xmm2				# s2
	movsd	xmm47, [rsp+216+rcx*8]		# left face
	subsd	xmm48, xmm45, xmm46		# right - s2
	subsd	xmm49, xmm46, xmm47		# s2 - left
	mulsd	xmm50, xmm48, xmm49
	cmpsd	xmm50, [rsp+112]			# <= 0
	jnbe	.Lcheck_done
	movsd	[rsp+160+rcx*8], xmm46		# right = s2
	movsd	[rsp+216+rcx*8], xmm46		# left = s2
.Lcheck_done:

	# Raise density and pressure to at least smalldens/smallpres
	# var 0 = density, var 4 = pressure
	cmp	ecx, 0
	jne	.Lnot_dens
	movsd	xmm51, [rsp+8]			# smalldens
	cmpsd	[rsp+160+rcx*8], xmm51
	jge	.Ldens_r_ok
	movsd	[rsp+160+rcx*8], xmm51
.Ldens_r_ok:
	cmpsd	[rsp+216+rcx*8], xmm51
	jge	.Ldens_l_ok
	movsd	[rsp+216+rcx*8], xmm51
.Ldens_l_ok:
	jmp	.Lvar_end
.Lnot_dens:
	cmp	ecx, 4
	jne	.Lvar_end
	movsd	xmm51, [rsp+16]			# smallpres
	cmpsd	[rsp+160+rcx*8], xmm51
	jge	.Lpres_r_ok
	movsd	[rsp+160+rcx*8], xmm51
.Lpres_r_ok:
	cmpsd	[rsp+216+rcx*8], xmm51
	jge	.Lpres_l_ok
	movsd	[rsp+216+rcx*8], xmm51
.Lpres_l_ok:
.Lvar_end:
	add	ecx, 1
	cmp	ecx, 7
	jl	.Lvar_loop

	# ============================================================
	# STEP 3: Riemann Solver
	# ============================================================
	# Left state: right face of cell f-1 = [rsp+160 + var*8]
	# Right state: left face of cell f = [rsp+216 + var*8]
	# Load:
	# xmm0 = rhoL, xmm1 = rhoL*uL, xmm2 = rhoL*vL, xmm3 = rhoL*wL
	# xmm4 = pL, xmm5 = gammaL, xmm6 = eL
	# xmm7 = rhoR, xmm8 = rhoR*uR, xmm9 = rhoR*vR, xmm10 = rhoR*wR
	# xmm11 = pR, xmm12 = gammaR, xmm13 = eR

	movsd	xmm0, [rsp+160]
	movsd	xmm1, [rsp+168]
	movsd	xmm2, [rsp+176]
	movsd	xmm3, [rsp+184]
	movsd	xmm4, [rsp+192]
	movsd	xmm5, [rsp+200]
	movsd	xmm6, [rsp+208]

	movsd	xmm7, [rsp+216]
	movsd	xmm8, [rsp+224]
	movsd	xmm9, [rsp+232]
	movsd	xmm10, [rsp+240]
	movsd	xmm11, [rsp+248]
	movsd	xmm12, [rsp+256]
	movsd	xmm13, [rsp+264]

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
	movsd	xmm15, [rsp+0]			# tiny
	cmpsd	xmm14, xmm15
	jge	.Lnot_tiny

	# Zero flux
	lea	r15, [r14+rax*40]
	movsd	[r15+0], [rsp+112]
	movsd	[r15+8], [rsp+112]
	movsd	[r15+16], [rsp+112]
	movsd	[r15+24], [rsp+112]
	movsd	[r15+32], [rsp+112]
	jmp	.Ldo_viscosity
.Lnot_tiny:

	# Sound speeds
	movsd	xmm14, xmm5
	divsd	xmm14, xmm14, xmm0
	mulsd	xmm14, xmm14, xmm4
	sqrtsd	xmm14, xmm14			# cL

	movsd	xmm15, xmm12
	divsd	xmm15, xmm15, xmm7
	mulsd	xmm15, xmm15, xmm11
	sqrtsd	xmm15, xmm15			# cR

	# Velocities
	movsd	xmm16, xmm1
	divsd	xmm16, xmm16, xmm0		# uL
	movsd	xmm17, xmm8
	divsd	xmm17, xmm17, xmm7		# uR

	# Conserved vectors
	# EL = 0.5*rhoL*(uL^2+vL^2+wL^2) + eL
	movsd	xmm18, [rsp+136]		# 0.5
	mulsd	xmm18, xmm18, xmm1
	mulsd	xmm18, xmm18, xmm16
	movsd	xmm19, [rsp+136]
	mulsd	xmm19, xmm19, xmm2
	mulsd	xmm19, xmm19, xmm2
	movsd	xmm20, [rsp+136]
	mulsd	xmm20, xmm20, xmm3
	mulsd	xmm20, xmm20, xmm3
	addsd	xmm18, xmm18, xmm19
	addsd	xmm18, xmm18, xmm20
	addsd	xmm18, xmm18, xmm6		# EL

	movsd	xmm21, [rsp+136]
	mulsd	xmm21, xmm21, xmm8
	mulsd	xmm21, xmm21, xmm17
	movsd	xmm22, [rsp+136]
	mulsd	xmm22, xmm22, xmm9
	mulsd	xmm22, xmm22, xmm9
	movsd	xmm23, [rsp+136]
	mulsd	xmm23, xmm23, xmm10
	mulsd	xmm23, xmm23, xmm10
	addsd	xmm21, xmm21, xmm22
	addsd	xmm21, xmm21, xmm23
	addsd	xmm21, xmm21, xmm13		# ER

	# SL = min(uL-cL, uR-cR), SR = max(uL+cL, uR+cR)
	subsd	xmm24, xmm16, xmm14
	addsd	xmm25, xmm16, xmm14
	subsd	xmm26, xmm17, xmm15
	addsd	xmm27, xmm17, xmm15

	movsd	xmm28, xmm24
	cmpsd	xmm28, xmm26
	jge	.Lsl_ok
	movsd	xmm28, xmm26
.Lsl_ok:
	movsd	xmm29, xmm25
	cmpsd	xmm29, xmm27
	jle	.Lsr_ok
	movsd	xmm29, xmm27
.Lsr_ok:

	# Physical fluxes
	# FL = (rhoL*uL, rhoL*uL^2+pL, rhoL*vL*uL, rhoL*wL*uL, (EL+pL)*uL)
	movsd	xmm30, xmm1
	movsd	xmm31, xmm1
	mulsd	xmm31, xmm31, xmm16
	addsd	xmm31, xmm31, xmm4
	mulsd	xmm32, xmm16, xmm2
	mulsd	xmm33, xmm16, xmm3
	addsd	xmm34, xmm18, xmm4
	mulsd	xmm34, xmm34, xmm16

	# FR
	movsd	xmm35, xmm8
	movsd	xmm36, xmm8
	mulsd	xmm36, xmm36, xmm17
	addsd	xmm36, xmm36, xmm11
	mulsd	xmm37, xmm17, xmm9
	mulsd	xmm38, xmm17, xmm10
	addsd	xmm39, xmm21, xmm11
	mulsd	xmm39, xmm39, xmm17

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
	cmpsd	xmm28, [rsp+112]
	jg	.Luse_left
	cmpsd	xmm29, [rsp+112]
	jl	.Luse_right

	# Hybrid formula: (SR*FL - SL*FR + SR*SL*(UR - UL)) / (SR - SL)
	subsd	xmm41, xmm29, xmm28		# SR - SL
	lea	r15, [r14+rax*40]

	# Component 0
	mulsd	xmm42, xmm29, xmm30
	mulsd	xmm43, xmm28, xmm35
	subsd	xmm42, xmm42, xmm43
	subsd	xmm44, xmm7, xmm0
	mulsd	xmm44, xmm44, xmm28
	mulsd	xmm44, xmm44, xmm29
	addsd	xmm42, xmm42, xmm44
	divsd	xmm42, xmm42, xmm41
	movsd	[r15+0], xmm42

	# Component 1
	mulsd	xmm42, xmm29, xmm31
	mulsd	xmm43, xmm28, xmm36
	subsd	xmm42, xmm42, xmm43
	subsd	xmm44, xmm8, xmm1
	mulsd	xmm44, xmm44, xmm28
	mulsd	xmm44, xmm44, xmm29
	addsd	xmm42, xmm42, xmm44
	divsd	xmm42, xmm42, xmm41
	movsd	[r15+8], xmm42

	# Component 2
	mulsd	xmm42, xmm29, xmm32
	mulsd	xmm43, xmm28, xmm37
	subsd	xmm42, xmm42, xmm43
	subsd	xmm44, xmm9, xmm2
	mulsd	xmm44, xmm44, xmm28
	mulsd	xmm44, xmm44, xmm29
	addsd	xmm42, xmm42, xmm44
	divsd	xmm42, xmm42, xmm41
	movsd	[r15+16], xmm42

	# Component 3
	mulsd	xmm42, xmm29, xmm33
	mulsd	xmm43, xmm28, xmm38
	subsd	xmm42, xmm42, xmm43
	subsd	xmm44, xmm10, xmm3
	mulsd	xmm44, xmm44, xmm28
	mulsd	xmm44, xmm44, xmm29
	addsd	xmm42, xmm42, xmm44
	divsd	xmm42, xmm42, xmm41
	movsd	[r15+24], xmm42

	# Component 4
	mulsd	xmm42, xmm29, xmm34
	mulsd	xmm43, xmm28, xmm39
	subsd	xmm42, xmm42, xmm43
	subsd	xmm44, xmm21, xmm18
	mulsd	xmm44, xmm44, xmm28
	mulsd	xmm44, xmm44, xmm29
	addsd	xmm42, xmm42, xmm44
	divsd	xmm42, xmm42, xmm41
	movsd	[r15+32], xmm42
	jmp	.Ldo_viscosity

.Lnot_hybrid:
	cmpsd	xmm28, [rsp+112]
	jge	.Luse_left
	cmpsd	xmm29, [rsp+112]
	jl	.Luse_right

	# HLLC
	mulsd	xmm40, xmm0, xmm28
	subsd	xmm40, xmm40, xmm1		# mL = rhoL*SL - rhoL*uL
	mulsd	xmm41, xmm7, xmm29
	subsd	xmm41, xmm41, xmm8		# mR = rhoR*SR - rhoR*uR

	mulsd	xmm42, xmm41, xmm17
	mulsd	xmm43, xmm40, xmm16
	subsd	xmm42, xmm42, xmm43
	addsd	xmm42, xmm42, xmm4
	subsd	xmm42, xmm42, xmm11
	subsd	xmm43, xmm41, xmm40
	divsd	xmm42, xmm42, xmm43		# qs

	subsd	xmm43, xmm42, xmm16
	mulsd	xmm43, xmm40, xmm43
	addsd	xmm43, xmm43, xmm4		# ps

	cmpsd	xmm42, [rsp+112]
	jge	.Lhllc_left

	# Right side, S = SR
	movsd	xmm44, xmm29		# S
	movsd	xmm45, xmm17		# u
	movsd	xmm46, xmm7		# rho
	movsd	xmm47, xmm8		# rho*u
	movsd	xmm48, xmm9		# rho*v
	movsd	xmm49, xmm10		# rho*w
	movsd	xmm50, xmm21		# E
	movsd	xmm51, xmm11		# p
	movsd	xmm52, xmm36		# phys_flux[1]
	movsd	xmm53, xmm37		# phys_flux[2]
	movsd	xmm54, xmm38		# phys_flux[3]
	movsd	xmm55, xmm39		# phys_flux[4]
	movsd	xmm56, xmm35		# phys_flux[0]
	jmp	.Lhllc_compute
.Lhllc_left:
	movsd	xmm44, xmm28		# S = SL
	movsd	xmm45, xmm16		# u = uL
	movsd	xmm46, xmm0		# rho
	movsd	xmm47, xmm1		# rho*u
	movsd	xmm48, xmm2		# rho*v
	movsd	xmm49, xmm3		# rho*w
	movsd	xmm50, xmm18		# E
	movsd	xmm51, xmm4		# p
	movsd	xmm52, xmm31		# phys_flux[1]
	movsd	xmm53, xmm32		# phys_flux[2]
	movsd	xmm54, xmm33		# phys_flux[3]
	movsd	xmm55, xmm34		# phys_flux[4]
	movsd	xmm56, xmm30		# phys_flux[0]
.Lhllc_compute:
	subsd	xmm57, xmm44, xmm45		# k = S - u
	subsd	xmm58, xmm44, xmm42		# d = S - qs

	divsd	xmm59, xmm46, xmm58
	mulsd	xmm59, xmm59, xmm57		# rho*
	mulsd	xmm60, xmm59, xmm42		# rho*u*
	divsd	xmm61, xmm48, xmm58
	mulsd	xmm61, xmm61, xmm57		# rho*v*
	divsd	xmm62, xmm49, xmm58
	mulsd	xmm62, xmm62, xmm57		# rho*w*
	mulsd	xmm63, xmm50, xmm57
	mulsd	xmm64, xmm43, xmm42
	mulsd	xmm65, xmm51, xmm45
	addsd	xmm63, xmm63, xmm64
	subsd	xmm63, xmm63, xmm65
	divsd	xmm63, xmm63, xmm58		# E*

	lea	r15, [r14+rax*40]

	# Component 0: flux0 = phys0 + S*(rho* - rho)
	subsd	xmm66, xmm59, xmm46
	mulsd	xmm66, xmm66, xmm44
	addsd	xmm66, xmm66, xmm56
	movsd	[r15+0], xmm66

	# Component 1
	subsd	xmm66, xmm60, xmm47
	mulsd	xmm66, xmm66, xmm44
	addsd	xmm66, xmm66, xmm52
	movsd	[r15+8], xmm66

	# Component 2
	subsd	xmm66, xmm61, xmm48
	mulsd	xmm66, xmm66, xmm44
	addsd	xmm66, xmm66, xmm53
	movsd	[r15+16], xmm66

	# Component 3
	subsd	xmm66, xmm62, xmm49
	mulsd	xmm66, xmm66, xmm44
	addsd	xmm66, xmm66, xmm54
	movsd	[r15+24], xmm66

	# Component 4
	subsd	xmm66, xmm63, xmm50
	mulsd	xmm66, xmm66, xmm44
	addsd	xmm66, xmm66, xmm55
	movsd	[r15+32], xmm66
	jmp	.Ldo_viscosity

.Luse_left:
	lea	r15, [r14+rax*40]
	movsd	[r15+0], xmm30
	movsd	[r15+8], xmm31
	movsd	[r15+16], xmm32
	movsd	[r15+24], xmm33
	movsd	[r15+32], xmm34
	jmp	.Ldo_viscosity

.Luse_right:
	lea	r15, [r14+rax*40]
	movsd	[r15+0], xmm35
	movsd	[r15+8], xmm36
	movsd	[r15+16], xmm37
	movsd	[r15+24], xmm38
	movsd	[r15+32], xmm39
	jmp	.Ldo_viscosity

.Ldo_viscosity:
	# STEP 4: Viscosity
	movsd	xmm0, [rsp+24]			# cvisc
	cmpsd	xmm0, [rsp+112]
	jbe	.Lno_visc

	mov	rbx, r11				# q
	mov	r15, rax
	imul	r15, r15, 56
	add	r15, 120
	movsd	xmm1, [rbx+r15]			# u_A = u(f-1)
	mov	r15, rax
	imul	r15, r15, 56
	add	r15, 176
	movsd	xmm2, [rbx+r15]			# u_B = u(f)
	subsd	xmm3, xmm1, xmm2
	cmpsd	xmm3, [rsp+112]
	jbe	.Lnu_zero
	jmp	.Lnu_done
.Lnu_zero:
	movsd	xmm3, [rsp+112]
.Lnu_done:
	mulsd	xmm3, xmm3, xmm0			# nu

	mov	r15, rax
	imul	r15, r15, 56
	add	r15, 112
	movsd	xmm5, [rbx+r15]			# rho_A
	movsd	xmm6, [rbx+r15+8]		# rho_A*u_A
	movsd	xmm7, [rbx+r15+16]		# rho_A*v_A
	movsd	xmm8, [rbx+r15+24]		# rho_A*w_A
	movsd	xmm9, [rbx+r15+48]		# e_A

	mov	r15, rax
	imul	r15, r15, 56
	add	r15, 168
	movsd	xmm10, [rbx+r15]			# rho_B
	movsd	xmm11, [rbx+r15+8]		# rho_B*u_B
	movsd	xmm12, [rbx+r15+16]		# rho_B*v_B
	movsd	xmm13, [rbx+r15+24]		# rho_B*w_B
	movsd	xmm14, [rbx+r15+48]		# e_B

	# E_A = 0.5*rho_A*(uA^2+vA^2+wA^2) + e_A
	movsd	xmm15, [rsp+136]
	divsd	xmm16, xmm6, xmm5
	mulsd	xmm15, xmm15, xmm6
	mulsd	xmm15, xmm15, xmm16
	divsd	xmm17, xmm7, xmm5
	mulsd	xmm18, [rsp+136], xmm7
	mulsd	xmm18, xmm18, xmm17
	divsd	xmm19, xmm8, xmm5
	mulsd	xmm20, [rsp+136], xmm8
	mulsd	xmm20, xmm20, xmm19
	addsd	xmm15, xmm15, xmm18
	addsd	xmm15, xmm15, xmm20
	addsd	xmm15, xmm15, xmm9

	# E_B
	divsd	xmm16, xmm11, xmm10
	mulsd	xmm18, [rsp+136], xmm11
	mulsd	xmm18, xmm18, xmm16
	divsd	xmm17, xmm12, xmm10
	mulsd	xmm19, [rsp+136], xmm12
	mulsd	xmm19, xmm19, xmm17
	divsd	xmm20, xmm13, xmm10
	mulsd	xmm21, [rsp+136], xmm13
	mulsd	xmm21, xmm21, xmm20
	addsd	xmm18, xmm18, xmm19
	addsd	xmm18, xmm18, xmm21
	addsd	xmm18, xmm18, xmm14

	lea	r15, [r14+rax*40]
	subsd	xmm16, xmm5, xmm10
	mulsd	xmm16, xmm16, xmm3
	addsd	[r15+0], [r15+0], xmm16

	subsd	xmm16, xmm6, xmm11
	mulsd	xmm16, xmm16, xmm3
	addsd	[r15+8], [r15+8], xmm16

	subsd	xmm16, xmm7, xmm12
	mulsd	xmm16, xmm16, xmm3
	addsd	[r15+16], [r15+16], xmm16

	subsd	xmm16, xmm8, xmm13
	mulsd	xmm16, xmm16, xmm3
	addsd	[r15+24], [r15+24], xmm16

	subsd	xmm16, xmm15, xmm18
	mulsd	xmm16, xmm16, xmm3
	addsd	[r15+32], [r15+32], xmm16

.Lno_visc:
	add	rax, 1
	jmp	.Lface_loop

.Lface_done:
	add	rsp, 256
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
