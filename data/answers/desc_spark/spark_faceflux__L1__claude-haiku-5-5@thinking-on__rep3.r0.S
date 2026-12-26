# spark_faceflux: WENO-style face reconstruction, flattening, Riemann flux
# (hybrid HLL/HLLC), and artificial viscosity.
# GNU as, AT&T syntax, x86-64 SysV. Scalar SSE2 only. No calls.

	.text
	.globl	spark_faceflux
	.type	spark_faceflux, @function

# ---------------- frame layout (byte offsets from %rsp) ----------------
	.equ	TINY,      0
	.equ	SMALLDENS, 8
	.equ	SMALLPRES, 16
	.equ	CVISC,     24
	.equ	FLAT,      32
	.equ	PREVR,     40		# right[c-1], 7 doubles
	.equ	CURL,      96		# left[c],    7 doubles
	.equ	CURR,      152		# right[c],   7 doubles
	.equ	S_CL,      208
	.equ	S_CR,      216
	.equ	S_EL,      224
	.equ	S_ER,      232
	.equ	S_SL,      240
	.equ	S_SR,      248
	.equ	S_QS,      256
	.equ	S_PS,      264
	.equ	S_S,       272
	.equ	S_EK,      280
	.equ	S_D,       288
	.equ	S_T,       296
	.equ	FL,        304		# 5 doubles
	.equ	FR,        344
	.equ	UL,        384
	.equ	UR,        424
	.equ	FRES,      464
	.equ	US,        504
	.equ	WR1,       544
	.equ	WR2,       552
	.equ	WR3,       560
	.equ	WL1,       568
	.equ	WL2,       576
	.equ	WL3,       584
	.equ	S_RR,      592
	.equ	CA,        600		# 5 doubles
	.equ	CB,        640		# 5 doubles
	.equ	FRAME,     680		# 680 mod 16 == 8, keeps 16-byte alignment

# ---------------- macros ----------------

# zero-flux test on one state value at \addr(%rsp)
	.macro CHKZERO addr
	movsd	\addr(%rsp), %xmm0
	ucomisd	%xmm15, %xmm0
	jbe	1f
	ucomisd	%xmm14, %xmm0
	jb	.Lzero
1:
	.endm

# derive c, E, U[5], F[5] for the 7-double state at \boff(%rsp)
	.macro DERIVE boff, cslot, eslot, uslot, fslot
	movsd	(\boff+40)(%rsp), %xmm0	# gamma
	mulsd	(\boff+32)(%rsp), %xmm0	# gamma*p
	divsd	(\boff+0)(%rsp), %xmm0	# /rho
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, \cslot(%rsp)	# c
	movsd	(\boff+8)(%rsp), %xmm0	# u
	mulsd	%xmm0, %xmm0
	movsd	(\boff+16)(%rsp), %xmm1	# v
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	(\boff+24)(%rsp), %xmm1	# w
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0		# ke
	movsd	C_05(%rip), %xmm1
	mulsd	(\boff+0)(%rsp), %xmm1	# 0.5*rho
	mulsd	%xmm0, %xmm1		# 0.5*rho*ke
	addsd	(\boff+48)(%rsp), %xmm1	# + re  -> E
	movsd	%xmm1, \eslot(%rsp)
	movsd	(\boff+0)(%rsp), %xmm2	# rho
	movsd	%xmm2, (\uslot+0)(%rsp)
	movsd	(\boff+8)(%rsp), %xmm3	# u
	movapd	%xmm2, %xmm4
	mulsd	%xmm3, %xmm4		# rho*u
	movsd	%xmm4, (\uslot+8)(%rsp)
	movsd	(\boff+16)(%rsp), %xmm5	# v
	movapd	%xmm2, %xmm6
	mulsd	%xmm5, %xmm6		# rho*v
	movsd	%xmm6, (\uslot+16)(%rsp)
	movsd	(\boff+24)(%rsp), %xmm7	# w
	movapd	%xmm2, %xmm8
	mulsd	%xmm7, %xmm8		# rho*w
	movsd	%xmm8, (\uslot+24)(%rsp)
	movsd	%xmm1, (\uslot+32)(%rsp)	# E
	movsd	%xmm4, (\fslot+0)(%rsp)	# rho*u
	movapd	%xmm4, %xmm9
	mulsd	%xmm3, %xmm9
	addsd	(\boff+32)(%rsp), %xmm9	# rho*u*u + p
	movsd	%xmm9, (\fslot+8)(%rsp)
	movapd	%xmm4, %xmm9
	mulsd	%xmm5, %xmm9		# rho*u*v
	movsd	%xmm9, (\fslot+16)(%rsp)
	movapd	%xmm4, %xmm9
	mulsd	%xmm7, %xmm9		# rho*u*w
	movsd	%xmm9, (\fslot+24)(%rsp)
	movapd	%xmm1, %xmm9
	addsd	(\boff+32)(%rsp), %xmm9	# E + p
	mulsd	%xmm3, %xmm9		# (E+p)*u
	movsd	%xmm9, (\fslot+32)(%rsp)
	.endm

# conserved-variable vector C_X of the raw state at \breg into \dst(%rsp)
	.macro CVEC breg, dst
	movsd	(\breg), %xmm0		# rho
	movsd	%xmm0, (\dst+0)(%rsp)
	movsd	8(\breg), %xmm1		# u
	movapd	%xmm0, %xmm2
	mulsd	%xmm1, %xmm2
	movsd	%xmm2, (\dst+8)(%rsp)
	movsd	16(\breg), %xmm3	# v
	movapd	%xmm0, %xmm4
	mulsd	%xmm3, %xmm4
	movsd	%xmm4, (\dst+16)(%rsp)
	movsd	24(\breg), %xmm5	# w
	movapd	%xmm0, %xmm6
	mulsd	%xmm5, %xmm6
	movsd	%xmm6, (\dst+24)(%rsp)
	movapd	%xmm1, %xmm7
	mulsd	%xmm1, %xmm7		# u*u
	movapd	%xmm3, %xmm8
	mulsd	%xmm3, %xmm8		# v*v
	addsd	%xmm8, %xmm7
	movapd	%xmm5, %xmm8
	mulsd	%xmm5, %xmm8		# w*w
	addsd	%xmm8, %xmm7		# ke
	movsd	C_05(%rip), %xmm8
	mulsd	%xmm0, %xmm8		# 0.5*rho
	mulsd	%xmm7, %xmm8		# 0.5*rho*ke
	addsd	48(\breg), %xmm8	# + re
	movsd	%xmm8, (\dst+32)(%rsp)
	.endm

# ---------------- entry ----------------
spark_faceflux:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$FRAME, %rsp

	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# q
	movq	%rdx, %r14		# shock
	movq	%rcx, %rbx		# hybrid
	movq	%r8,  %r15		# flux
	movsd	%xmm0, TINY(%rsp)
	movsd	%xmm1, SMALLDENS(%rsp)
	movsd	%xmm2, SMALLPRES(%rsp)
	movsd	%xmm3, CVISC(%rsp)
	movq	$-1, %rbp		# c = -1

# ================= main loop over cells c = -1 .. n =================
.Lmain:
	# ---------- flattening coefficient for cell c ----------
	leaq	3(%rbp), %rax
	imulq	$56, %rax, %rax
	addq	%r13, %rax		# rax = &cell(c-1)
	movsd	C_1(%rip), %xmm7	# m = 1
	movl	$3, %ecx
.Lflat:
	movsd	88(%rax), %xmm0		# p[j+1]
	subsd	-24(%rax), %xmm0	# - p[j-1]
	andpd	K_ABS(%rip), %xmm0	# d1
	movsd	144(%rax), %xmm1	# p[j+2]
	subsd	-80(%rax), %xmm1	# - p[j-2]
	andpd	K_ABS(%rip), %xmm1	# d2
	movsd	C_1e99(%rip), %xmm2
	maxsd	%xmm2, %xmm1		# max(d2, 1e-99)
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2		# beta
	movsd	40(%rax), %xmm3		# gamma[j]
	mulsd	32(%rax), %xmm3		# * p[j]
	movapd	%xmm0, %xmm4
	divsd	%xmm3, %xmm4		# z
	movsd	C_085(%rip), %xmm3
	subsd	%xmm2, %xmm3		# 0.85 - beta
	movsd	C_085(%rip), %xmm5
	subsd	C_075(%rip), %xmm5	# 0.85 - 0.75
	divsd	%xmm5, %xmm3
	movsd	C_1(%rip), %xmm6
	minsd	%xmm3, %xmm6		# min(1, t)
	xorpd	%xmm8, %xmm8
	maxsd	%xmm6, %xmm8		# g = max(0, .)
	movsd	-48(%rax), %xmm9	# u[j-1]
	ucomisd	64(%rax), %xmm9		# u[j-1] vs u[j+1]
	jbe	.Lflat_else
	movsd	C_075(%rip), %xmm10
	subsd	%xmm4, %xmm10		# 0.75 - z
	divsd	C_05(%rip), %xmm10	# /(0.75-0.25)
	movsd	C_1(%rip), %xmm11
	minsd	%xmm10, %xmm11
	maxsd	%xmm11, %xmm8		# g = max(g, .)
	jmp	.Lflat_min
.Lflat_else:
	movsd	C_1(%rip), %xmm8	# g = 1
.Lflat_min:
	minsd	%xmm8, %xmm7		# m = min(m, g)
	addq	$56, %rax
	decl	%ecx
	jnz	.Lflat
	movsd	%xmm7, FLAT(%rsp)

	# ---------- face-state reconstruction for cell c ----------
	movq	%rbp, %rdx
	addq	$4, %rdx
	imulq	$56, %rdx, %rdx
	addq	%r13, %rdx		# rdx = &cell(c), advanced by 8 per variable
	xorl	%ecx, %ecx		# k = variable index
.Lk:
	movsd	-112(%rdx), %xmm0	# s0
	movsd	-56(%rdx), %xmm1	# s1
	movsd	(%rdx), %xmm2		# s2
	movsd	56(%rdx), %xmm3		# s3
	movsd	112(%rdx), %xmm4	# s4

	# b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2
	movapd	%xmm1, %xmm5
	addsd	%xmm1, %xmm5		# 2s1
	movapd	%xmm0, %xmm6
	subsd	%xmm5, %xmm6
	addsd	%xmm2, %xmm6		# A1
	movapd	%xmm1, %xmm5
	mulsd	C_4(%rip), %xmm5	# 4s1
	movapd	%xmm0, %xmm7
	subsd	%xmm5, %xmm7
	movapd	%xmm2, %xmm5
	mulsd	C_3(%rip), %xmm5	# 3s2
	addsd	%xmm5, %xmm7		# B1
	mulsd	%xmm6, %xmm6
	mulsd	C_1312(%rip), %xmm6
	mulsd	%xmm7, %xmm7
	mulsd	C_025(%rip), %xmm7
	addsd	%xmm7, %xmm6
	movapd	%xmm6, %xmm8		# b1

	# b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2
	movapd	%xmm2, %xmm5
	addsd	%xmm2, %xmm5		# 2s2
	movapd	%xmm1, %xmm6
	subsd	%xmm5, %xmm6
	addsd	%xmm3, %xmm6		# A2
	movapd	%xmm1, %xmm7
	subsd	%xmm3, %xmm7		# B2
	mulsd	%xmm6, %xmm6
	mulsd	C_1312(%rip), %xmm6
	mulsd	%xmm7, %xmm7
	mulsd	C_025(%rip), %xmm7
	addsd	%xmm7, %xmm6
	movapd	%xmm6, %xmm9		# b2

	# b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2
	movapd	%xmm3, %xmm5
	addsd	%xmm3, %xmm5		# 2s3
	movapd	%xmm2, %xmm6
	subsd	%xmm5, %xmm6
	addsd	%xmm4, %xmm6		# A3
	movapd	%xmm2, %xmm7
	mulsd	C_3(%rip), %xmm7	# 3s2
	movapd	%xmm3, %xmm5
	mulsd	C_4(%rip), %xmm5	# 4s3
	subsd	%xmm5, %xmm7
	addsd	%xmm4, %xmm7		# B3
	mulsd	%xmm6, %xmm6
	mulsd	C_1312(%rip), %xmm6
	mulsd	%xmm7, %xmm7
	mulsd	C_025(%rip), %xmm7
	addsd	%xmm7, %xmm6
	movapd	%xmm6, %xmm10		# b3

	# tau = |b1 - b3|
	movapd	%xmm8, %xmm11
	subsd	%xmm10, %xmm11
	andpd	K_ABS(%rip), %xmm11

	# c_k = 1 + tau/(b_k + 1e-36)
	movapd	%xmm8, %xmm15
	addsd	C_1e36(%rip), %xmm15
	movapd	%xmm11, %xmm12
	divsd	%xmm15, %xmm12
	addsd	C_1(%rip), %xmm12	# c1
	movapd	%xmm9, %xmm15
	addsd	C_1e36(%rip), %xmm15
	movapd	%xmm11, %xmm13
	divsd	%xmm15, %xmm13
	addsd	C_1(%rip), %xmm13	# c2
	movapd	%xmm10, %xmm15
	addsd	C_1e36(%rip), %xmm15
	movapd	%xmm11, %xmm14
	divsd	%xmm15, %xmm14
	addsd	C_1(%rip), %xmm14	# c3

	# right weights: a = (0.1*c1, 0.6*c2, 0.3*c3)
	movapd	%xmm12, %xmm0
	mulsd	C_01(%rip), %xmm0
	movapd	%xmm13, %xmm1
	mulsd	C_06(%rip), %xmm1
	movapd	%xmm14, %xmm2
	mulsd	C_03(%rip), %xmm2
	movapd	%xmm0, %xmm3
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3		# sum
	movapd	%xmm0, %xmm4
	divsd	%xmm3, %xmm4
	movsd	%xmm4, WR1(%rsp)
	movapd	%xmm1, %xmm4
	divsd	%xmm3, %xmm4
	movsd	%xmm4, WR2(%rsp)
	movapd	%xmm2, %xmm4
	divsd	%xmm3, %xmm4
	movsd	%xmm4, WR3(%rsp)

	# left weights: a = (0.3*c1, 0.6*c2, 0.1*c3)
	movapd	%xmm12, %xmm0
	mulsd	C_03(%rip), %xmm0
	movapd	%xmm13, %xmm1
	mulsd	C_06(%rip), %xmm1
	movapd	%xmm14, %xmm2
	mulsd	C_01(%rip), %xmm2
	movapd	%xmm0, %xmm3
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3
	movapd	%xmm0, %xmm4
	divsd	%xmm3, %xmm4
	movsd	%xmm4, WL1(%rsp)
	movapd	%xmm1, %xmm4
	divsd	%xmm3, %xmm4
	movsd	%xmm4, WL2(%rsp)
	movapd	%xmm2, %xmm4
	divsd	%xmm3, %xmm4
	movsd	%xmm4, WL3(%rsp)

	# right stencil polynomial -> S_RR
	movsd	-112(%rdx), %xmm0
	movsd	-56(%rdx), %xmm1
	movsd	(%rdx), %xmm2
	movsd	56(%rdx), %xmm3
	movsd	112(%rdx), %xmm4
	movapd	%xmm0, %xmm5
	addsd	%xmm0, %xmm5		# 2s0
	movapd	%xmm1, %xmm6
	mulsd	C_7(%rip), %xmm6
	subsd	%xmm6, %xmm5		# 2s0-7s1
	movapd	%xmm2, %xmm6
	mulsd	C_11(%rip), %xmm6
	addsd	%xmm6, %xmm5		# X1r
	mulsd	WR1(%rsp), %xmm5
	divsd	C_6(%rip), %xmm5
	movapd	%xmm2, %xmm6
	mulsd	C_5(%rip), %xmm6	# 5s2
	subsd	%xmm1, %xmm6		# 5s2-s1
	movapd	%xmm3, %xmm7
	addsd	%xmm3, %xmm7		# 2s3
	addsd	%xmm7, %xmm6		# X2r
	mulsd	WR2(%rsp), %xmm6
	divsd	C_6(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movapd	%xmm2, %xmm6
	addsd	%xmm2, %xmm6		# 2s2
	movapd	%xmm3, %xmm7
	mulsd	C_5(%rip), %xmm7	# 5s3
	addsd	%xmm7, %xmm6
	subsd	%xmm4, %xmm6		# X3r
	mulsd	WR3(%rsp), %xmm6
	divsd	C_6(%rip), %xmm6
	addsd	%xmm6, %xmm5		# r_raw
	movsd	%xmm5, S_RR(%rsp)

	# left stencil polynomial -> xmm5
	movapd	%xmm1, %xmm5
	mulsd	C_5(%rip), %xmm5
	subsd	%xmm0, %xmm5		# 5s1-s0
	movapd	%xmm2, %xmm6
	addsd	%xmm2, %xmm6		# 2s2
	addsd	%xmm6, %xmm5		# X1l
	mulsd	WL1(%rsp), %xmm5
	divsd	C_6(%rip), %xmm5
	movapd	%xmm1, %xmm6
	addsd	%xmm1, %xmm6		# 2s1
	movapd	%xmm2, %xmm7
	mulsd	C_5(%rip), %xmm7	# 5s2
	addsd	%xmm7, %xmm6
	subsd	%xmm3, %xmm6		# X2l
	mulsd	WL2(%rsp), %xmm6
	divsd	C_6(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movapd	%xmm2, %xmm6
	mulsd	C_11(%rip), %xmm6	# 11s2
	movapd	%xmm3, %xmm7
	mulsd	C_7(%rip), %xmm7	# 7s3
	subsd	%xmm7, %xmm6
	movapd	%xmm4, %xmm7
	addsd	%xmm4, %xmm7		# 2s4
	addsd	%xmm7, %xmm6		# X3l
	mulsd	WL3(%rsp), %xmm6
	divsd	C_6(%rip), %xmm6
	addsd	%xmm6, %xmm5		# l_raw

	# blend with flattening: flat*poly + (1-flat)*s2
	movsd	FLAT(%rsp), %xmm7
	movsd	C_1(%rip), %xmm8
	subsd	%xmm7, %xmm8		# 1 - flat
	movsd	(%rdx), %xmm10		# s2
	movsd	S_RR(%rsp), %xmm9
	mulsd	%xmm7, %xmm9
	movapd	%xmm10, %xmm11
	mulsd	%xmm8, %xmm11
	addsd	%xmm11, %xmm9		# r
	mulsd	%xmm7, %xmm5
	movapd	%xmm10, %xmm11
	mulsd	%xmm8, %xmm11
	addsd	%xmm11, %xmm5		# l

	# monotonicity: if (r-s2)*(s2-l) <= 0 then r = l = s2
	movapd	%xmm9, %xmm11
	subsd	%xmm10, %xmm11		# r - s2
	movapd	%xmm10, %xmm12
	subsd	%xmm5, %xmm12		# s2 - l
	mulsd	%xmm12, %xmm11
	xorpd	%xmm13, %xmm13
	ucomisd	%xmm13, %xmm11
	jp	.Lkeep
	ja	.Lkeep
	movapd	%xmm10, %xmm9
	movapd	%xmm10, %xmm5
.Lkeep:
	movsd	%xmm9, CURR(%rsp,%rcx,8)	# right[c][k]
	movsd	%xmm5, CURL(%rsp,%rcx,8)	# left[c][k]

	addq	$8, %rdx
	incq	%rcx
	cmpq	$7, %rcx
	jne	.Lk

	# clamp rho and p in left[c] and right[c]
	movsd	CURL(%rsp), %xmm0
	maxsd	SMALLDENS(%rsp), %xmm0
	movsd	%xmm0, CURL(%rsp)
	movsd	(CURL+32)(%rsp), %xmm0
	maxsd	SMALLPRES(%rsp), %xmm0
	movsd	%xmm0, (CURL+32)(%rsp)
	movsd	CURR(%rsp), %xmm0
	maxsd	SMALLDENS(%rsp), %xmm0
	movsd	%xmm0, CURR(%rsp)
	movsd	(CURR+32)(%rsp), %xmm0
	maxsd	SMALLPRES(%rsp), %xmm0
	movsd	%xmm0, (CURR+32)(%rsp)

	# ---------- face flux for face f = c (skip when c = -1) ----------
	testq	%rbp, %rbp
	js	.Lnoflux

	xorpd	%xmm15, %xmm15		# zero
	movsd	TINY(%rsp), %xmm14
	CHKZERO	PREVR
	CHKZERO	CURL
	CHKZERO	(PREVR+32)
	CHKZERO	(CURL+32)

	DERIVE	PREVR, S_CL, S_EL, UL, FL
	DERIVE	CURL,  S_CR, S_ER, UR, FR

	# SL = min(uL - cL, uR - cR)
	movsd	(PREVR+8)(%rsp), %xmm0
	subsd	S_CL(%rsp), %xmm0
	movsd	(CURL+8)(%rsp), %xmm1
	subsd	S_CR(%rsp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	%xmm0, S_SL(%rsp)
	# SR = max(uL + cL, uR + cR)
	movsd	(PREVR+8)(%rsp), %xmm0
	addsd	S_CL(%rsp), %xmm0
	movsd	(CURL+8)(%rsp), %xmm1
	addsd	S_CR(%rsp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, S_SR(%rsp)

	# hybrid selection: shock[f] (cell f-1) or shock[f+1] (cell f)
	testq	%rbx, %rbx
	jz	.Lstd
	movq	(%r14,%rbp,8), %rax
	testq	%rax, %rax
	jnz	.Lhyb
	movq	8(%r14,%rbp,8), %rax
	testq	%rax, %rax
	jnz	.Lhyb

# ---- standard HLLC ----
.Lstd:
	xorpd	%xmm1, %xmm1
	movsd	S_SL(%rsp), %xmm0
	ucomisd	%xmm1, %xmm0
	jae	.Lcopy_L		# SL >= 0 -> F_L

	# A_R = SR - uR (xmm0), A_L = SL - uL (xmm1)
	movsd	S_SR(%rsp), %xmm0
	subsd	(CURL+8)(%rsp), %xmm0
	movsd	S_SL(%rsp), %xmm1
	subsd	(PREVR+8)(%rsp), %xmm1
	# num = rhoR*uR*A_R - rhoL*uL*A_L + pL - pR
	movsd	(CURL+0)(%rsp), %xmm2
	mulsd	(CURL+8)(%rsp), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	(PREVR+0)(%rsp), %xmm3
	mulsd	(PREVR+8)(%rsp), %xmm3
	mulsd	%xmm1, %xmm3
	subsd	%xmm3, %xmm2
	addsd	(PREVR+32)(%rsp), %xmm2
	subsd	(CURL+32)(%rsp), %xmm2
	# den = rhoR*A_R - rhoL*A_L
	movsd	(CURL+0)(%rsp), %xmm3
	mulsd	%xmm0, %xmm3
	movsd	(PREVR+0)(%rsp), %xmm4
	mulsd	%xmm1, %xmm4
	subsd	%xmm4, %xmm3
	divsd	%xmm3, %xmm2		# qs
	movsd	%xmm2, S_QS(%rsp)
	# ps = rhoL*A_L*(qs-uL) + pL
	movsd	(PREVR+0)(%rsp), %xmm4
	mulsd	%xmm1, %xmm4
	movapd	%xmm2, %xmm5
	subsd	(PREVR+8)(%rsp), %xmm5
	mulsd	%xmm5, %xmm4
	addsd	(PREVR+32)(%rsp), %xmm4
	movsd	%xmm4, S_PS(%rsp)

	xorpd	%xmm1, %xmm1
	movsd	S_QS(%rsp), %xmm0
	ucomisd	%xmm1, %xmm0
	jae	.Lchoose_L		# qs >= 0 -> K = L
	movsd	S_SR(%rsp), %xmm0
	ucomisd	%xmm1, %xmm0
	jae	.Lchoose_R		# SR >= 0 -> K = R
	jmp	.Lcopy_R		# otherwise F = F_R

.Lchoose_L:
	movl	$PREVR, %edi		# K raw state
	movl	$FL, %esi		# K flux
	movl	$UL, %r9d		# K conserved
	movsd	S_SL(%rsp), %xmm0
	movsd	%xmm0, S_S(%rsp)
	movsd	S_EL(%rsp), %xmm0
	movsd	%xmm0, S_EK(%rsp)
	jmp	.Ldo_K
.Lchoose_R:
	movl	$CURL, %edi
	movl	$FR, %esi
	movl	$UR, %r9d
	movsd	S_SR(%rsp), %xmm0
	movsd	%xmm0, S_S(%rsp)
	movsd	S_ER(%rsp), %xmm0
	movsd	%xmm0, S_EK(%rsp)
.Ldo_K:
	# A = S - uK (xmm0), d = S - qs (xmm1)
	movsd	S_S(%rsp), %xmm0
	subsd	8(%rsp,%rdi), %xmm0
	movsd	S_S(%rsp), %xmm1
	subsd	S_QS(%rsp), %xmm1
	movsd	%xmm1, S_D(%rsp)
	# fac = rhoK*A/d
	movsd	0(%rsp,%rdi), %xmm2
	mulsd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2
	movsd	%xmm2, US+0(%rsp)
	# Us1 = fac*qs
	movapd	%xmm2, %xmm3
	mulsd	S_QS(%rsp), %xmm3
	movsd	%xmm3, US+8(%rsp)
	# Us2 = rhoK*vK*A/d
	movsd	0(%rsp,%rdi), %xmm3
	mulsd	16(%rsp,%rdi), %xmm3
	mulsd	%xmm0, %xmm3
	divsd	%xmm1, %xmm3
	movsd	%xmm3, US+16(%rsp)
	# Us3 = rhoK*wK*A/d
	movsd	0(%rsp,%rdi), %xmm3
	mulsd	24(%rsp,%rdi), %xmm3
	mulsd	%xmm0, %xmm3
	divsd	%xmm1, %xmm3
	movsd	%xmm3, US+24(%rsp)
	# Us4 = EK*A/d + (ps*qs - pK*uK)/d
	movsd	S_EK(%rsp), %xmm3
	mulsd	%xmm0, %xmm3
	divsd	%xmm1, %xmm3
	movsd	S_PS(%rsp), %xmm4
	mulsd	S_QS(%rsp), %xmm4
	movsd	32(%rsp,%rdi), %xmm5
	mulsd	8(%rsp,%rdi), %xmm5
	subsd	%xmm5, %xmm4
	divsd	%xmm1, %xmm4
	addsd	%xmm4, %xmm3
	movsd	%xmm3, US+32(%rsp)
	# F = F_K + S*(Us - U_K)
	movsd	S_S(%rsp), %xmm7
	xorl	%ecx, %ecx
.Lfk:
	leaq	(%r9,%rcx,8), %rax	# offset of U_K[i]
	leaq	(%rsi,%rcx,8), %rdx	# offset of F_K[i]
	movsd	US(%rsp,%rcx,8), %xmm0
	subsd	(%rsp,%rax), %xmm0
	mulsd	%xmm7, %xmm0
	addsd	(%rsp,%rdx), %xmm0
	movsd	%xmm0, FRES(%rsp,%rcx,8)
	incq	%rcx
	cmpq	$5, %rcx
	jne	.Lfk
	jmp	.Lflux_done

# ---- hybrid branch (shock present) ----
.Lhyb:
	xorpd	%xmm1, %xmm1
	movsd	S_SL(%rsp), %xmm0
	ucomisd	%xmm1, %xmm0
	ja	.Lcopy_L		# SL > 0 -> F_L
	movsd	S_SR(%rsp), %xmm0
	ucomisd	%xmm1, %xmm0
	jb	.Lcopy_R		# SR < 0 -> F_R
	# HLL: (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL)
	xorl	%ecx, %ecx
.Lhll:
	movsd	S_SR(%rsp), %xmm0
	mulsd	FL(%rsp,%rcx,8), %xmm0
	movsd	S_SL(%rsp), %xmm1
	mulsd	FR(%rsp,%rcx,8), %xmm1
	subsd	%xmm1, %xmm0
	movsd	S_SR(%rsp), %xmm2
	mulsd	S_SL(%rsp), %xmm2
	movsd	UR(%rsp,%rcx,8), %xmm3
	subsd	UL(%rsp,%rcx,8), %xmm3
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm0
	movsd	S_SR(%rsp), %xmm1
	subsd	S_SL(%rsp), %xmm1
	divsd	%xmm1, %xmm0
	movsd	%xmm0, FRES(%rsp,%rcx,8)
	incq	%rcx
	cmpq	$5, %rcx
	jne	.Lhll
	jmp	.Lflux_done

# ---- copy a flux array into FRES (source offset in %esi) ----
.Lcopy_L:
	movl	$FL, %esi
	jmp	.Lcopy5
.Lcopy_R:
	movl	$FR, %esi
.Lcopy5:
	xorl	%ecx, %ecx
.Lc5:
	leaq	(%rsi,%rcx,8), %rax
	movsd	(%rsp,%rax), %xmm0
	movsd	%xmm0, FRES(%rsp,%rcx,8)
	incq	%rcx
	cmpq	$5, %rcx
	jne	.Lc5
	jmp	.Lflux_done

# ---- zero flux ----
.Lzero:
	xorpd	%xmm0, %xmm0
	xorl	%ecx, %ecx
.Lz5:
	movsd	%xmm0, FRES(%rsp,%rcx,8)
	incq	%rcx
	cmpq	$5, %rcx
	jne	.Lz5
	# fall through

# ---- artificial viscosity and store ----
.Lflux_done:
	leaq	3(%rbp), %rax
	imulq	$56, %rax, %rax
	addq	%r13, %rax		# rax = &cell(f-1) = A
	# nu = cvisc * max(uA - uB, 0)
	movsd	8(%rax), %xmm1
	subsd	64(%rax), %xmm1
	xorpd	%xmm2, %xmm2
	maxsd	%xmm2, %xmm1
	mulsd	CVISC(%rsp), %xmm1
	movsd	%xmm1, S_T(%rsp)
	CVEC	%rax, CA
	leaq	56(%rax), %rdx		# B = cell f
	CVEC	%rdx, CB
	movsd	S_T(%rsp), %xmm7
	leaq	(%rbp,%rbp,4), %r10	# 5*f
	xorl	%ecx, %ecx
.Lvisc:
	movsd	CA(%rsp,%rcx,8), %xmm0
	subsd	CB(%rsp,%rcx,8), %xmm0	# C_A - C_B
	mulsd	%xmm7, %xmm0
	addsd	FRES(%rsp,%rcx,8), %xmm0
	leaq	(%r10,%rcx), %rdx
	movsd	%xmm0, (%r15,%rdx,8)
	incq	%rcx
	cmpq	$5, %rcx
	jne	.Lvisc

# ---- shift right[c] -> right[c-1] for the next cell ----
.Lnoflux:
	xorl	%ecx, %ecx
.Lcp:
	movsd	CURR(%rsp,%rcx,8), %xmm0
	movsd	%xmm0, PREVR(%rsp,%rcx,8)
	incq	%rcx
	cmpq	$7, %rcx
	jne	.Lcp

	incq	%rbp
	cmpq	%r12, %rbp
	jle	.Lmain

	addq	$FRAME, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	spark_faceflux, .-spark_faceflux

# ---------------- constants ----------------
	.section .rodata
	.p2align 4
K_ABS:
	.quad	0x7fffffffffffffff, 0x7fffffffffffffff
	.p2align 3
C_1:		.double 1.0
C_05:		.double 0.5
C_01:		.double 0.1
C_03:		.double 0.3
C_06:		.double 0.6
C_3:		.double 3.0
C_4:		.double 4.0
C_5:		.double 5.0
C_6:		.double 6.0
C_7:		.double 7.0
C_11:		.double 11.0
C_1312:		.double 1.0833333333333333
C_025:		.double 0.25
C_085:		.double 0.85
C_075:		.double 0.75
C_1e36:		.double 1e-36
C_1e99:		.double 1e-99

	.section .note.GNU-stack,"",@progbits
