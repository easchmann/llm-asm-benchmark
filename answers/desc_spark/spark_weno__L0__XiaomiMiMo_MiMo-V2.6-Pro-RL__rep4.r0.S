# x86-64 (SSE2) implementation of
#
#   void spark_weno(long n, const double *q, const double *flat,
#                   double smalldens, double smallpres,
#                   double *qm, double *qp);
#
# GNU as, AT&T syntax, System V AMD64.  No external calls.
#
# Layout reminders:
#   q   : 7 doubles per cell for cells -2 .. n+1 (n+4 cells)
#   flat: n doubles
#   qm/qp: 7 doubles per cell, cells 0 .. n-1
#
# Register usage (all caller saved, we call nothing):
#   rcx = &qm[7*i]      r8 = &qp[7*i]      r9 = &q[7*(i+2)]
#   rdx = &flat[i]      r11 = remaining cell count
#   xmm0..4 : s0..s4 (two variables per pass, or the single variable 6)
#   xmm14   : f in both lanes, xmm15 : (1.0-f) in both lanes
#   xmm6/xmm7: results up / um
#   stack : [0]=smalldens, [8]=smallpres

# ---------------------------------------------------------------- macros

# WENOCALC: compute the two face values for the two variables currently
# loaded in xmm0..xmm4 (lane 0 = variable v, lane 1 = variable v+1).
# Inputs : xmm0=s0, xmm1=s1, xmm2=s2, xmm3=s3, xmm4=s4 (low+high lane),
#          xmm14 = f, xmm15 = 1-f
# Outputs: xmm6 = up, xmm7 = um
# The b1/b2/b3 are kept in xmm12/xmm13/xmm11 while both faces are built.

	.macro WENOCALC
	# ---------------- beta1 ----------------
	movapd	%xmm1, %xmm5
	mulpd	LC2(%rip), %xmm5		# 2*s1
	movapd	%xmm0, %xmm8
	subpd	%xmm5, %xmm8			# s0 - 2*s1
	addpd	%xmm2, %xmm8			# t
	movapd	%xmm1, %xmm5
	mulpd	LC4(%rip), %xmm5		# 4*s1
	movapd	%xmm0, %xmm9
	subpd	%xmm5, %xmm9			# s0 - 4*s1
	movapd	%xmm2, %xmm5
	mulpd	LC3(%rip), %xmm5		# 3*s2
	addpd	%xmm5, %xmm9			# u
	mulpd	%xmm8, %xmm8			# t*t
	mulpd	LC1312(%rip), %xmm8		# 13/12*t*t
	mulpd	%xmm9, %xmm9			# u*u
	mulpd	LC025(%rip), %xmm9		# 0.25*u*u
	addpd	%xmm9, %xmm8
	movapd	%xmm8, %xmm12			# b1

	# ---------------- beta2 ----------------
	movapd	%xmm2, %xmm5
	mulpd	LC2(%rip), %xmm5		# 2*s2
	movapd	%xmm1, %xmm8
	subpd	%xmm5, %xmm8
	addpd	%xmm3, %xmm8			# t
	movapd	%xmm1, %xmm9
	subpd	%xmm3, %xmm9			# u = s1-s3
	mulpd	%xmm8, %xmm8
	mulpd	LC1312(%rip), %xmm8
	mulpd	%xmm9, %xmm9
	mulpd	LC025(%rip), %xmm9
	addpd	%xmm9, %xmm8
	movapd	%xmm8, %xmm13			# b2

	# ---------------- beta3 ----------------
	movapd	%xmm3, %xmm5
	mulpd	LC2(%rip), %xmm5		# 2*s3
	movapd	%xmm2, %xmm8
	subpd	%xmm5, %xmm8
	addpd	%xmm4, %xmm8			# t
	movapd	%xmm2, %xmm9
	mulpd	LC3(%rip), %xmm9		# 3*s2
	movapd	%xmm3, %xmm5
	mulpd	LC4(%rip), %xmm5		# 4*s3
	subpd	%xmm5, %xmm9			# 3*s2 - 4*s3
	addpd	%xmm4, %xmm9			# u
	mulpd	%xmm8, %xmm8
	mulpd	LC1312(%rip), %xmm8
	mulpd	%xmm9, %xmm9
	mulpd	LC025(%rip), %xmm9
	addpd	%xmm9, %xmm8
	movapd	%xmm8, %xmm11			# b3

	# ---------------- tau and the scaled beta's ----------------
	movapd	%xmm12, %xmm5
	subpd	%xmm11, %xmm5
	andpd	LCABS(%rip), %xmm5		# tau = |b1-b3|

	movapd	%xmm12, %xmm10
	addpd	LC1E36(%rip), %xmm10
	movapd	%xmm5, %xmm8
	divpd	%xmm10, %xmm8
	addpd	LCONE(%rip), %xmm8
	movapd	%xmm8, %xmm12			# b1 = 1 + tau/(b1+1e-36)

	movapd	%xmm13, %xmm10
	addpd	LC1E36(%rip), %xmm10
	movapd	%xmm5, %xmm8
	divpd	%xmm10, %xmm8
	addpd	LCONE(%rip), %xmm8
	movapd	%xmm8, %xmm13			# b2

	movapd	%xmm11, %xmm10
	addpd	LC1E36(%rip), %xmm10
	movapd	%xmm5, %xmm8
	divpd	%xmm10, %xmm8
	addpd	LCONE(%rip), %xmm8
	movapd	%xmm8, %xmm11			# b3

	# ---------------- up (right face / stencil weights 0.1 0.6 0.3) ----------------
	movapd	%xmm12, %xmm8
	mulpd	LC01(%rip), %xmm8		# a1
	movapd	%xmm13, %xmm9
	mulpd	LC06(%rip), %xmm9		# a2
	movapd	%xmm11, %xmm10
	mulpd	LC03(%rip), %xmm10		# a3
	movapd	%xmm8, %xmm5
	addpd	%xmm9, %xmm5
	addpd	%xmm10, %xmm5			# a1+a2+a3
	movapd	LCONE(%rip), %xmm7
	divpd	%xmm5, %xmm7			# inv
	mulpd	%xmm7, %xmm8			# inv*a1
	mulpd	%xmm7, %xmm9			# inv*a2
	mulpd	%xmm7, %xmm10			# inv*a3

	# L1 = 2/6*s0 - 7/6*s1 + 11/6*s2
	movapd	%xmm1, %xmm5
	mulpd	LCm76(%rip), %xmm5
	movapd	%xmm0, %xmm7
	mulpd	LC26(%rip), %xmm7
	addpd	%xmm5, %xmm7
	movapd	%xmm2, %xmm5
	mulpd	LC116(%rip), %xmm5
	addpd	%xmm5, %xmm7
	mulpd	%xmm7, %xmm8			# T1

	# L2 = -1/6*s1 + 5/6*s2 + 2/6*s3
	movapd	%xmm1, %xmm5
	mulpd	LCm16(%rip), %xmm5
	movapd	%xmm2, %xmm7
	mulpd	LC56(%rip), %xmm7
	addpd	%xmm5, %xmm7
	movapd	%xmm3, %xmm5
	mulpd	LC26(%rip), %xmm5
	addpd	%xmm5, %xmm7
	mulpd	%xmm7, %xmm9			# T2
	addpd	%xmm9, %xmm8			# T1+T2

	# L3 = 2/6*s2 + 5/6*s3 - 1/6*s4
	movapd	%xmm2, %xmm5
	mulpd	LC26(%rip), %xmm5
	movapd	%xmm3, %xmm7
	mulpd	LC56(%rip), %xmm7
	addpd	%xmm5, %xmm7
	movapd	%xmm4, %xmm5
	mulpd	LCm16(%rip), %xmm5
	addpd	%xmm5, %xmm7
	mulpd	%xmm7, %xmm10			# T3
	addpd	%xmm10, %xmm8			# up

	mulpd	%xmm14, %xmm8			# f*up
	movapd	%xmm2, %xmm7
	mulpd	%xmm15, %xmm7			# (1-f)*s2
	addpd	%xmm7, %xmm8
	movapd	%xmm8, %xmm6			# final up

	# ---------------- um (left face / stencil weights 0.3 0.6 0.1) ----------------
	movapd	%xmm12, %xmm8
	mulpd	LC03(%rip), %xmm8		# a1
	movapd	%xmm13, %xmm9
	mulpd	LC06(%rip), %xmm9		# a2
	movapd	%xmm11, %xmm10
	mulpd	LC01(%rip), %xmm10		# a3
	movapd	%xmm8, %xmm5
	addpd	%xmm9, %xmm5
	addpd	%xmm10, %xmm5
	movapd	LCONE(%rip), %xmm7
	divpd	%xmm5, %xmm7			# inv
	mulpd	%xmm7, %xmm8
	mulpd	%xmm7, %xmm9
	mulpd	%xmm7, %xmm10

	# L1 = -1/6*s0 + 5/6*s1 + 2/6*s2
	movapd	%xmm0, %xmm5
	mulpd	LCm16(%rip), %xmm5
	movapd	%xmm1, %xmm7
	mulpd	LC56(%rip), %xmm7
	addpd	%xmm5, %xmm7
	movapd	%xmm2, %xmm5
	mulpd	LC26(%rip), %xmm5
	addpd	%xmm5, %xmm7
	mulpd	%xmm7, %xmm8

	# L2 = 2/6*s1 + 5/6*s2 - 1/6*s3
	movapd	%xmm1, %xmm5
	mulpd	LC26(%rip), %xmm5
	movapd	%xmm2, %xmm7
	mulpd	LC56(%rip), %xmm7
	addpd	%xmm5, %xmm7
	movapd	%xmm3, %xmm5
	mulpd	LCm16(%rip), %xmm5
	addpd	%xmm5, %xmm7
	mulpd	%xmm7, %xmm9
	addpd	%xmm9, %xmm8

	# L3 = 11/6*s2 - 7/6*s3 + 2/6*s4
	movapd	%xmm2, %xmm5
	mulpd	LC116(%rip), %xmm5
	movapd	%xmm3, %xmm7
	mulpd	LCm76(%rip), %xmm7
	addpd	%xmm5, %xmm7
	movapd	%xmm4, %xmm5
	mulpd	LC26(%rip), %xmm5
	addpd	%xmm5, %xmm7
	mulpd	%xmm7, %xmm10
	addpd	%xmm10, %xmm8			# um

	mulpd	%xmm14, %xmm8			# f*um
	movapd	%xmm2, %xmm7
	mulpd	%xmm15, %xmm7			# (1-f)*s2
	addpd	%xmm7, %xmm8
	movapd	%xmm8, %xmm7			# final um

	# ---------------- limiter: (up-s2)*(s2-um) <= 0 -> both = s2 ----------------
	movapd	%xmm6, %xmm5
	subpd	%xmm2, %xmm5			# up - s2
	movapd	%xmm2, %xmm8
	subpd	%xmm7, %xmm8			# s2 - um
	mulpd	%xmm8, %xmm5			# p

	movapd	%xmm5, %xmm9
	cmppd	$2, LCZERO(%rip), %xmm9		# mask = (p <= 0)
	movapd	%xmm9, %xmm10
	andpd	%xmm2, %xmm9			# mask ? s2 : 0
	andnpd	%xmm6, %xmm10			# mask ? 0 : up
	por	%xmm9, %xmm10
	movapd	%xmm10, %xmm6			# up final

	movapd	%xmm5, %xmm9
	cmppd	$2, LCZERO(%rip), %xmm9
	movapd	%xmm9, %xmm10
	andpd	%xmm2, %xmm9
	andnpd	%xmm7, %xmm10
	por	%xmm9, %xmm10
	movapd	%xmm10, %xmm7			# um final
	.endm

# WENOPAIR: two variables (v = off/8 and v = off/8 + 1) of the cell in %r9.
	.macro WENOPAIR off
	movupd	-112+\off(%r9), %xmm0
	movupd	-56+\off(%r9), %xmm1
	movupd	\off(%r9), %xmm2
	movupd	56+\off(%r9), %xmm3
	movupd	112+\off(%r9), %xmm4
	WENOCALC
	movupd	%xmm7, \off(%rcx)		# qm = um
	movupd	%xmm6, \off(%r8)		# qp = up
	.endm

# WENOONE: the single trailing variable (v = off/8), only the low lane matters.
	.macro WENOONE off
	movsd	-112+\off(%r9), %xmm0
	movsd	-56+\off(%r9), %xmm1
	movsd	\off(%r9), %xmm2
	movsd	56+\off(%r9), %xmm3
	movsd	112+\off(%r9), %xmm4
	WENOCALC
	movsd	%xmm7, \off(%rcx)
	movsd	%xmm6, \off(%r8)
	.endm

# ---------------------------------------------------------------- code

	.text
	.p2align 4
	.globl	spark_weno
	.type	spark_weno, @function
spark_weno:
	cmpq	$0, %rdi
	jle	.Lret

	subq	$16, %rsp
	movsd	%xmm0, (%rsp)			# smalldens
	movsd	%xmm1, 8(%rsp)			# smallpres

	movq	%rdi, %r11			# cell counter
	leaq	112(%rsi), %r9			# &q[7*(i+2)] for i = 0

	.p2align 4
.Lcell:
	# flatten factor for this cell, duplicated into both lanes
	movsd	(%rdx), %xmm14
	movhpd	(%rdx), %xmm14
	movapd	LCONE(%rip), %xmm15
	subpd	%xmm14, %xmm15			# 1.0 - f in both lanes

	WENOPAIR 0				# v = 0, 1
	WENOPAIR 16				# v = 2, 3
	WENOPAIR 32				# v = 4, 5
	WENOONE  48				# v = 6

	# floors: DENS at offset 0, PRES at offset 32
	movsd	(%rcx), %xmm5
	maxsd	(%rsp), %xmm5
	movsd	%xmm5, (%rcx)
	movsd	32(%rcx), %xmm5
	maxsd	8(%rsp), %xmm5
	movsd	%xmm5, 32(%rcx)

	movsd	(%r8), %xmm5
	maxsd	(%rsp), %xmm5
	movsd	%xmm5, (%r8)
	movsd	32(%r8), %xmm5
	maxsd	8(%rsp), %xmm5
	movsd	%xmm5, 32(%r8)

	addq	$56, %r9			# next cell in q
	addq	$56, %rcx			# next cell in qm
	addq	$56, %r8			# next cell in qp
	addq	$8, %rdx			# next flat entry
	decq	%r11
	jnz	.Lcell

	addq	$16, %rsp
.Lret:
	ret
	.size	spark_weno, .-spark_weno

# ---------------------------------------------------------------- constants

	.section	.rodata
	.p2align 4
LCZERO:	.quad	0, 0
	.p2align 4
LCONE:	.quad	0x3FF0000000000000, 0x3FF0000000000000
	.p2align 4
LC2:	.quad	0x4000000000000000, 0x4000000000000000		# 2.0
	.p2align 4
LC3:	.quad	0x4008000000000000, 0x4008000000000000		# 3.0
	.p2align 4
LC4:	.quad	0x4010000000000000, 0x4010000000000000		# 4.0
	.p2align 4
LC1312:	.quad	0x3FF1555555555555, 0x3FF1555555555555		# 13/12
	.p2align 4
LC025:	.quad	0x3FD0000000000000, 0x3FD0000000000000		# 0.25
	.p2align 4
LC1E36:	.double	1e-36, 1e-36
	.p2align 4
LC01:	.quad	0x3FB999999999999A, 0x3FB999999999999A		# 0.1
	.p2align 4
LC06:	.quad	0x3FE3333333333333, 0x3FE3333333333333		# 0.6
	.p2align 4
LC03:	.quad	0x3FD3333333333333, 0x3FD3333333333333		# 0.3
	.p2align 4
LC26:	.quad	0x3FD5555555555555, 0x3FD5555555555555		# 2/6
	.p2align 4
LC56:	.quad	0x3FEAAAAAAAAAAAAA, 0x3FEAAAAAAAAAAAAA		# 5/6
	.p2align 4
LC116:	.quad	0x3FFD555555555555, 0x3FFD555555555555		# 11/6
	.p2align 4
LCm76:	.quad	0xBFF2AAAAAAAAAAAAB, 0xBFF2AAAAAAAAAAAAB	# -7/6
	.p2align 4
LCm16:	.quad	0xBFC5555555555555, 0xBFC5555555555555		# -1/6
	.p2align 4
LCABS:	.quad	0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF

	.section	.note.GNU-stack,"",@progbits
