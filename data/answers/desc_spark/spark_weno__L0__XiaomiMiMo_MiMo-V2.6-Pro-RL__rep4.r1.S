# spark_weno.S
#
#   void spark_weno(long n, const double *q, const double *flat,
#                   double smalldens, double smallpres,
#                   double *qm, double *qp);
#
# GNU as, AT&T syntax, x86-64 Linux, System V AMD64 ABI.
# SSE2 only (no AVX-512, no external calls).
#
# Data layout:
#   q    : 7 doubles per cell for cells -2 .. n+1  (n+4 cells)
#   flat : n doubles (one per cell 0 .. n-1)
#   qm/qp: 7 doubles per cell for cells 0 .. n-1
#
# The lambda/self weights (13/12, 2/6, 5/6, 11/6, -7/6, -1/6,
# 0.1, 0.3, 0.6) are rebuilt at function entry with correctly
# rounded divisions of exact integer doubles, so their bit
# patterns are exactly the ones a C compiler would constant
# fold for the same expressions.  All of them are kept as
# 16 byte ("two lane") constants in a small table on the stack.
#
# Stack frame (rsp is 16-byte aligned):
#   rsp+0           : smalldens
#   rsp+8           : smallpres
#   rsp+16 ..       : pair-constant table (17 slots of 16 bytes)

	.set	PCONE,   16		# 1.0
	.set	PCTWO,   32		# 2.0
	.set	PCTHREE, 48		# 3.0
	.set	PCFOUR,  64		# 4.0
	.set	PC1312,  80		# 13/12
	.set	PC025,   96		# 0.25
	.set	PC1E36, 112		# 1e-36
	.set	PC01,   128		# 0.1
	.set	PC06,   144		# 0.6
	.set	PC03,   160		# 0.3
	.set	PC26,   176		# 2/6
	.set	PC56,   192		# 5/6
	.set	PC116,  208		# 11/6
	.set	PCM76,  224		# -7/6
	.set	PCM16,  240		# -1/6
	.set	PCZERO, 256		# 0.0
	.set	PCABS,  272		# |.| mask

# ------------------------------------------------------------------ macros

# WENOCALC: compute the two face values for the two variables that are
# currently held in xmm0..xmm4 (lane 0 = variable v, lane 1 = v+1).
#
#  in : xmm0=s0 xmm1=s1 xmm2=s2 xmm3=s3 xmm4=s4
#       xmm14 = f (duplicated), xmm15 = 1-f (duplicated)
#  out: xmm6 = up (right face), xmm7 = um (left face)

	.macro WENOCALC

	# ---------------- b1 ----------------
	movapd	%xmm1, %xmm5
	mulpd	PCTWO(%rsp), %xmm5		# 2*s1
	movapd	%xmm0, %xmm8
	subpd	%xmm5, %xmm8			# s0-2*s1
	addpd	%xmm2, %xmm8			# t
	movapd	%xmm1, %xmm5
	mulpd	PCFOUR(%rsp), %xmm5		# 4*s1
	movapd	%xmm0, %xmm9
	subpd	%xmm5, %xmm9			# s0-4*s1
	movapd	%xmm2, %xmm5
	mulpd	PCTHREE(%rsp), %xmm5		# 3*s2
	addpd	%xmm5, %xmm9			# u
	mulpd	%xmm8, %xmm8			# t*t
	mulpd	PC1312(%rsp), %xmm8
	mulpd	%xmm9, %xmm9			# u*u
	mulpd	PC025(%rsp), %xmm9
	addpd	%xmm9, %xmm8			# b1
	movapd	%xmm8, %xmm12

	# ---------------- b2 ----------------
	movapd	%xmm2, %xmm5
	mulpd	PCTWO(%rsp), %xmm5		# 2*s2
	movapd	%xmm1, %xmm8
	subpd	%xmm5, %xmm8
	addpd	%xmm3, %xmm8			# t
	movapd	%xmm1, %xmm9
	subpd	%xmm3, %xmm9			# u
	mulpd	%xmm8, %xmm8
	mulpd	PC1312(%rsp), %xmm8
	mulpd	%xmm9, %xmm9
	mulpd	PC025(%rsp), %xmm9
	addpd	%xmm9, %xmm8			# b2
	movapd	%xmm8, %xmm13

	# ---------------- b3 ----------------
	movapd	%xmm3, %xmm5
	mulpd	PCTWO(%rsp), %xmm5		# 2*s3
	movapd	%xmm2, %xmm8
	subpd	%xmm5, %xmm8
	addpd	%xmm4, %xmm8			# t
	movapd	%xmm2, %xmm9
	mulpd	PCTHREE(%rsp), %xmm9		# 3*s2
	movapd	%xmm3, %xmm5
	mulpd	PCFOUR(%rsp), %xmm5		# 4*s3
	subpd	%xmm5, %xmm9			# 3*s2-4*s3
	addpd	%xmm4, %xmm9			# u
	mulpd	%xmm8, %xmm8
	mulpd	PC1312(%rsp), %xmm8
	mulpd	%xmm9, %xmm9
	mulpd	PC025(%rsp), %xmm9
	addpd	%xmm9, %xmm8			# b3
	movapd	%xmm8, %xmm11

	# ---------------- tau = |b1-b3| ----------------
	movapd	%xmm12, %xmm5
	subpd	%xmm11, %xmm5
	andpd	PCABS(%rsp), %xmm5		# tau

	# ---------------- 1 + tau/(bi+1e-36) ----------------
	movapd	%xmm12, %xmm10
	addpd	PC1E36(%rsp), %xmm10
	movapd	%xmm5, %xmm8
	divpd	%xmm10, %xmm8
	addpd	PCONE(%rsp), %xmm8
	movapd	%xmm8, %xmm12			# b1

	movapd	%xmm13, %xmm10
	addpd	PC1E36(%rsp), %xmm10
	movapd	%xmm5, %xmm8
	divpd	%xmm10, %xmm8
	addpd	PCONE(%rsp), %xmm8
	movapd	%xmm8, %xmm13			# b2

	movapd	%xmm11, %xmm10
	addpd	PC1E36(%rsp), %xmm10
	movapd	%xmm5, %xmm8
	divpd	%xmm10, %xmm8
	addpd	PCONE(%rsp), %xmm8
	movapd	%xmm8, %xmm11			# b3

	# ---------------- up : weights 0.1 0.6 0.3 ----------------
	movapd	%xmm12, %xmm8
	mulpd	PC01(%rsp), %xmm8		# a1
	movapd	%xmm13, %xmm9
	mulpd	PC06(%rsp), %xmm9		# a2
	movapd	%xmm11, %xmm10
	mulpd	PC03(%rsp), %xmm10		# a3
	movapd	%xmm8, %xmm5
	addpd	%xmm9, %xmm5
	addpd	%xmm10, %xmm5			# a1+a2+a3
	movapd	PCONE(%rsp), %xmm7
	divpd	%xmm5, %xmm7			# inv
	mulpd	%xmm7, %xmm8			# inv*a1
	mulpd	%xmm7, %xmm9			# inv*a2
	mulpd	%xmm7, %xmm10			# inv*a3

	# 2/6*s0 - 7/6*s1 + 11/6*s2
	movapd	%xmm1, %xmm5
	mulpd	PCM76(%rsp), %xmm5
	movapd	%xmm0, %xmm7
	mulpd	PC26(%rsp), %xmm7
	addpd	%xmm5, %xmm7
	movapd	%xmm2, %xmm5
	mulpd	PC116(%rsp), %xmm5
	addpd	%xmm5, %xmm7
	mulpd	%xmm7, %xmm8			# T1

	# -1/6*s1 + 5/6*s2 + 2/6*s3
	movapd	%xmm1, %xmm5
	mulpd	PCM16(%rsp), %xmm5
	movapd	%xmm2, %xmm7
	mulpd	PC56(%rsp), %xmm7
	addpd	%xmm5, %xmm7
	movapd	%xmm3, %xmm5
	mulpd	PC26(%rsp), %xmm5
	addpd	%xmm5, %xmm7
	mulpd	%xmm7, %xmm9			# T2
	addpd	%xmm9, %xmm8

	# 2/6*s2 + 5/6*s3 - 1/6*s4
	movapd	%xmm2, %xmm5
	mulpd	PC26(%rsp), %xmm5
	movapd	%xmm3, %xmm7
	mulpd	PC56(%rsp), %xmm7
	addpd	%xmm5, %xmm7
	movapd	%xmm4, %xmm5
	mulpd	PCM16(%rsp), %xmm5
	addpd	%xmm5, %xmm7
	mulpd	%xmm7, %xmm10			# T3
	addpd	%xmm10, %xmm8			# up

	mulpd	%xmm14, %xmm8			# f*up
	movapd	%xmm2, %xmm7
	mulpd	%xmm15, %xmm7			# (1-f)*s2
	addpd	%xmm7, %xmm8
	movapd	%xmm8, %xmm6			# final up

	# ---------------- um : weights 0.3 0.6 0.1 ----------------
	movapd	%xmm12, %xmm8
	mulpd	PC03(%rsp), %xmm8		# a1
	movapd	%xmm13, %xmm9
	mulpd	PC06(%rsp), %xmm9		# a2
	movapd	%xmm11, %xmm10
	mulpd	PC01(%rsp), %xmm10		# a3
	movapd	%xmm8, %xmm5
	addpd	%xmm9, %xmm5
	addpd	%xmm10, %xmm5
	movapd	PCONE(%rsp), %xmm7
	divpd	%xmm5, %xmm7			# inv
	mulpd	%xmm7, %xmm8
	mulpd	%xmm7, %xmm9
	mulpd	%xmm7, %xmm10

	# -1/6*s0 + 5/6*s1 + 2/6*s2
	movapd	%xmm0, %xmm5
	mulpd	PCM16(%rsp), %xmm5
	movapd	%xmm1, %xmm7
	mulpd	PC56(%rsp), %xmm7
	addpd	%xmm5, %xmm7
	movapd	%xmm2, %xmm5
	mulpd	PC26(%rsp), %xmm5
	addpd	%xmm5, %xmm7
	mulpd	%xmm7, %xmm8

	# 2/6*s1 + 5/6*s2 - 1/6*s3
	movapd	%xmm1, %xmm5
	mulpd	PC26(%rsp), %xmm5
	movapd	%xmm2, %xmm7
	mulpd	PC56(%rsp), %xmm7
	addpd	%xmm5, %xmm7
	movapd	%xmm3, %xmm5
	mulpd	PCM16(%rsp), %xmm5
	addpd	%xmm5, %xmm7
	mulpd	%xmm7, %xmm9
	addpd	%xmm9, %xmm8

	# 11/6*s2 - 7/6*s3 + 2/6*s4
	movapd	%xmm2, %xmm5
	mulpd	PC116(%rsp), %xmm5
	movapd	%xmm3, %xmm7
	mulpd	PCM76(%rsp), %xmm7
	addpd	%xmm5, %xmm7
	movapd	%xmm4, %xmm5
	mulpd	PC26(%rsp), %xmm5
	addpd	%xmm5, %xmm7
	mulpd	%xmm7, %xmm10
	addpd	%xmm10, %xmm8			# um

	mulpd	%xmm14, %xmm8			# f*um
	movapd	%xmm2, %xmm7
	mulpd	%xmm15, %xmm7			# (1-f)*s2
	addpd	%xmm7, %xmm8
	movapd	%xmm8, %xmm7			# final um

	# ---------------- limiter ----------------
	movapd	%xmm6, %xmm5
	subpd	%xmm2, %xmm5			# up - s2
	movapd	%xmm2, %xmm8
	subpd	%xmm7, %xmm8			# s2 - um
	mulpd	%xmm8, %xmm5			# p

	movapd	%xmm5, %xmm9
	cmppd	$2, PCZERO(%rsp), %xmm9		# mask = (p <= 0)
	movapd	%xmm9, %xmm10
	andpd	%xmm2, %xmm9			# mask & s2
	andnpd	%xmm6, %xmm10			# !mask & up
	por	%xmm9, %xmm10
	movapd	%xmm10, %xmm6			# up final

	movapd	%xmm5, %xmm9
	cmppd	$2, PCZERO(%rsp), %xmm9
	movapd	%xmm9, %xmm10
	andpd	%xmm2, %xmm9
	andnpd	%xmm7, %xmm10
	por	%xmm9, %xmm10
	movapd	%xmm10, %xmm7			# um final
	.endm

# Two variables (v = off/8, v = off/8 + 1)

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

# The single trailing variable (v = off/8)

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

# ------------------------------------------------------------------ code

	.text
	.p2align 4
	.globl	spark_weno
	.type	spark_weno, @function
spark_weno:
	cmpq	$1, %rdi
	jl	.Lret

	subq	$296, %rsp			# rsp == 0 (mod 16)
	movsd	%xmm0, (%rsp)			# smalldens
	movsd	%xmm1, 8(%rsp)			# smallpres

	# ---- build the 2-lane constant table --------------------------

	movsd	K1(%rip), %xmm0
	unpcklpd %xmm0, %xmm0
	movupd	%xmm0, PCONE(%rsp)

	movsd	K2(%rip), %xmm0
	unpcklpd %xmm0, %xmm0
	movupd	%xmm0, PCTWO(%rsp)

	movsd	K3(%rip), %xmm0
	unpcklpd %xmm0, %xmm0
	movupd	%xmm0, PCTHREE(%rsp)

	movsd	K4(%rip), %xmm0
	unpcklpd %xmm0, %xmm0
	movupd	%xmm0, PCFOUR(%rsp)

	movsd	K025(%rip), %xmm0
	unpcklpd %xmm0, %xmm0
	movupd	%xmm0, PC025(%rsp)

	movsd	KE36(%rip), %xmm0
	unpcklpd %xmm0, %xmm0
	movupd	%xmm0, PC1E36(%rsp)

	xorpd	%xmm0, %xmm0
	movupd	%xmm0, PCZERO(%rsp)

	movupd	QABS(%rip), %xmm0
	movupd	%xmm0, PCABS(%rsp)

	# 13/12
	movsd	K13(%rip), %xmm0
	movsd	K12(%rip), %xmm1
	divsd	%xmm1, %xmm0
	unpcklpd %xmm0, %xmm0
	movupd	%xmm0, PC1312(%rsp)

	# 0.1 = 1/10
	movsd	K1(%rip), %xmm0
	movsd	K10(%rip), %xmm1
	divsd	%xmm1, %xmm0
	unpcklpd %xmm0, %xmm0
	movupd	%xmm0, PC01(%rsp)

	# 0.6 = 6/10
	movsd	K6(%rip), %xmm0
	movsd	K10(%rip), %xmm1
	divsd	%xmm1, %xmm0
	unpcklpd %xmm0, %xmm0
	movupd	%xmm0, PC06(%rsp)

	# 0.3 = 3/10
	movsd	K3(%rip), %xmm0
	movsd	K10(%rip), %xmm1
	divsd	%xmm1, %xmm0
	unpcklpd %xmm0, %xmm0
	movupd	%xmm0, PC03(%rsp)

	# 2/6
	movsd	K2(%rip), %xmm0
	movsd	K6(%rip), %xmm1
	divsd	%xmm1, %xmm0
	unpcklpd %xmm0, %xmm0
	movupd	%xmm0, PC26(%rsp)

	# 5/6
	movsd	K5(%rip), %xmm0
	movsd	K6(%rip), %xmm1
	divsd	%xmm1, %xmm0
	unpcklpd %xmm0, %xmm0
	movupd	%xmm0, PC56(%rsp)

	# 11/6
	movsd	K11(%rip), %xmm0
	movsd	K6(%rip), %xmm1
	divsd	%xmm1, %xmm0
	unpcklpd %xmm0, %xmm0
	movupd	%xmm0, PC116(%rsp)

	# -7/6
	movsd	KN7(%rip), %xmm0
	movsd	K6(%rip), %xmm1
	divsd	%xmm1, %xmm0
	unpcklpd %xmm0, %xmm0
	movupd	%xmm0, PCM76(%rsp)

	# -1/6
	movsd	KN1(%rip), %xmm0
	movsd	K6(%rip), %xmm1
	divsd	%xmm1, %xmm0
	unpcklpd %xmm0, %xmm0
	movupd	%xmm0, PCM16(%rsp)

	# ---- main loop ------------------------------------------------
	# rcx = &qm[7*i]   r8 = &qp[7*i]   r9 = &q[7*(i+2)]   rdx = &flat[i]
	leaq	112(%rsi), %r9

	.p2align 4
.Lcell:
	movsd	(%rdx), %xmm14
	movhpd	(%rdx), %xmm14			# f in both lanes
	movapd	PCONE(%rsp), %xmm15
	subpd	%xmm14, %xmm15			# 1-f in both lanes

	WENOPAIR 0				# v = 0,1
	WENOPAIR 16				# v = 2,3
	WENOPAIR 32				# v = 4,5
	WENOONE  48				# v = 6

	# density / pressure floors
	movsd	(%rcx), %xmm5			# qm[0] = DENS
	maxsd	(%rsp), %xmm5
	movsd	%xmm5, (%rcx)
	movsd	32(%rcx), %xmm5			# qm[4] = PRES
	maxsd	8(%rsp), %xmm5
	movsd	%xmm5, 32(%rcx)

	movsd	(%r8), %xmm5			# qp[0] = DENS
	maxsd	(%rsp), %xmm5
	movsd	%xmm5, (%r8)
	movsd	32(%r8), %xmm5			# qp[4] = PRES
	maxsd	8(%rsp), %xmm5
	movsd	%xmm5, 32(%r8)

	addq	$56, %r9
	addq	$56, %rcx
	addq	$56, %r8
	addq	$8, %rdx
	decq	%rdi
	jnz	.Lcell

	addq	$296, %rsp
.Lret:
	ret
	.size	spark_weno, .-spark_weno

# ------------------------------------------------------------------ rodata

	.section	.rodata
	.p2align 3
K1:	.quad	0x3FF0000000000000		# 1.0
K2:	.quad	0x4000000000000000		# 2.0
K3:	.quad	0x4008000000000000		# 3.0
K4:	.quad	0x4010000000000000		# 4.0
K5:	.quad	0x4014000000000000		# 5.0
K6:	.quad	0x4018000000000000		# 6.0
KN7:	.quad	0xC01C000000000000		# -7.0
K10:	.quad	0x4024000000000000		# 10.0
K11:	.quad	0x4026000000000000		# 11.0
K12:	.quad	0x4028000000000000		# 12.0
K13:	.quad	0x402A000000000000		# 13.0
K025:	.quad	0x3FD0000000000000		# 0.25
KN1:	.quad	0xBFF0000000000000		# -1.0
	.p2align 4
KE36:	.double	1e-36
	.p2align 4
QABS:	.quad	0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF

	.section	.note.GNU-stack,"",@progbits
