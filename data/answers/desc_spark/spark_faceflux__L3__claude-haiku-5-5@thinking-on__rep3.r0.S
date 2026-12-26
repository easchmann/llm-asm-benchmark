# spark_faceflux - x86-64 System V, GNU as (AT&T syntax)
# Scalar SSE2 only. No calls. Streams over faces with fixed-size stack frame.

	.text
	.globl	spark_faceflux
	.type	spark_faceflux, @function

# ---------------------------------------------------------------------------
# Stack frame layout (offsets from %rsp)
# ---------------------------------------------------------------------------
	.set TINY,      0
	.set SMALLDENS, 8
	.set SMALLPRES, 16
	.set CVISC,     24
	.set HYB,       32
	.set COEF,      40
	.set OCOEF,     48
	.set SLS,       56
	.set SRS,       64
	.set SRSL,      72
	.set DEN,       80
	.set QS,        88
	.set PS,        96
	.set NU,        104
	.set LB,        128		# left  Riemann block (19 doubles)
	.set RB,        280		# right Riemann block (19 doubles)
	.set VA,        432		# conserved vector of cell f-1 (5 doubles)
	.set VB,        472		# conserved vector of cell f   (5 doubles)
	.set PREV_R,    512		# right-face state of cell f-1 (7 doubles)
	.set CUR_R,     568		# right-face state of cell f   (7 doubles)
	.set CUR_L,     624		# left-face  state of cell f   (7 doubles)
	.set FRAME,     688

# stencil byte offsets relative to cell base (cell c+j, var k at base+56j+8k)
	.set OS0, -112
	.set OS1, -56
	.set OS2, 0
	.set OS3, 56
	.set OS4, 112

# ---------------------------------------------------------------------------
# Macros
# ---------------------------------------------------------------------------

# Flattening contribution of j = c + J; minimises into %xmm8.
.macro FLAT J
	movsd	(56*((\J)+1)+32)(%r10), %xmm0	# p_{j+1}
	subsd	(56*((\J)-1)+32)(%r10), %xmm0	# - p_{j-1}
	andpd	ABSMASK(%rip), %xmm0		# d
	movsd	(56*((\J)+2)+32)(%r10), %xmm1	# p_{j+2}
	subsd	(56*((\J)-2)+32)(%r10), %xmm1	# - p_{j-2}
	andpd	ABSMASK(%rip), %xmm1
	maxsd	K1EM99(%rip), %xmm1		# dd = max(|dp|, 1e-99)
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2			# beta = d/dd
	movsd	(56*(\J)+40)(%r10), %xmm3	# gamma_j
	mulsd	(56*(\J)+32)(%r10), %xmm3	# gamma_j * p_j
	movapd	%xmm0, %xmm4
	divsd	%xmm3, %xmm4			# z = d/(gamma_j p_j)
	movsd	K1(%rip), %xmm6			# val = 1
	movsd	(56*((\J)+1)+8)(%r10), %xmm5	# u_{j+1}
	ucomisd	(56*((\J)-1)+8)(%r10), %xmm5	# compare with u_{j-1}
	jae	.Lfl\@				# not smaller -> val = 1
	movsd	K085(%rip), %xmm6
	subsd	%xmm2, %xmm6			# 0.85 - beta
	divsd	KD1(%rip), %xmm6
	maxsd	KZERO(%rip), %xmm6
	minsd	K1(%rip), %xmm6			# clamp 0..1
	movsd	K075(%rip), %xmm7
	subsd	%xmm4, %xmm7			# 0.75 - z
	divsd	K05(%rip), %xmm7
	minsd	K1(%rip), %xmm7			# cap at 1
	maxsd	%xmm7, %xmm6
.Lfl\@:
	minsd	%xmm6, %xmm8
.endm

# Early zero test for a density/pressure at memory operand \addr.
.macro ZCHK addr
	movsd	\addr, %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jbe	.Lzc\@
	ucomisd	TINY(%rsp), %xmm0
	jb	.Lzero
.Lzc\@:
.endm

# Build Riemann side block at dst from primitive state at src (frame offsets).
.macro SIDE src, dst
	movsd	\src+0(%rsp), %xmm0
	movsd	%xmm0, \dst+0(%rsp)
	movsd	\src+8(%rsp), %xmm0
	movsd	%xmm0, \dst+8(%rsp)
	movsd	\src+16(%rsp), %xmm0
	movsd	%xmm0, \dst+16(%rsp)
	movsd	\src+24(%rsp), %xmm0
	movsd	%xmm0, \dst+24(%rsp)
	movsd	\src+32(%rsp), %xmm0
	movsd	%xmm0, \dst+32(%rsp)
	movsd	\src+40(%rsp), %xmm0
	movsd	%xmm0, \dst+40(%rsp)
	movsd	\src+48(%rsp), %xmm0
	movsd	%xmm0, \dst+48(%rsp)
	# sound speed c = sqrt(gamma p / rho)  -> +56
	movsd	\dst+40(%rsp), %xmm0
	mulsd	\dst+32(%rsp), %xmm0
	divsd	\dst+0(%rsp), %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, \dst+56(%rsp)
	# E = 0.5 rho (u^2+v^2+w^2) + e  -> +64
	movsd	\dst+8(%rsp), %xmm0
	mulsd	%xmm0, %xmm0
	movsd	\dst+16(%rsp), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	\dst+24(%rsp), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	mulsd	\dst+0(%rsp), %xmm0
	mulsd	K05(%rip), %xmm0
	addsd	\dst+48(%rsp), %xmm0
	movsd	%xmm0, \dst+64(%rsp)
	# conserved: rho, rho u, rho v, rho w, E  -> +72 .. +104
	movsd	\dst+0(%rsp), %xmm0
	movsd	%xmm0, \dst+72(%rsp)
	movsd	\dst+0(%rsp), %xmm1
	mulsd	\dst+8(%rsp), %xmm1
	movsd	%xmm1, \dst+80(%rsp)
	movsd	%xmm1, \dst+112(%rsp)		# phys0 = rho u
	movsd	\dst+0(%rsp), %xmm1
	mulsd	\dst+16(%rsp), %xmm1
	movsd	%xmm1, \dst+88(%rsp)
	movsd	\dst+0(%rsp), %xmm1
	mulsd	\dst+24(%rsp), %xmm1
	movsd	%xmm1, \dst+96(%rsp)
	movsd	\dst+64(%rsp), %xmm0
	movsd	%xmm0, \dst+104(%rsp)
	# physical flux -> +112 .. +144
	movsd	\dst+80(%rsp), %xmm0
	mulsd	\dst+8(%rsp), %xmm0
	addsd	\dst+32(%rsp), %xmm0
	movsd	%xmm0, \dst+120(%rsp)
	movsd	\dst+80(%rsp), %xmm0
	mulsd	\dst+16(%rsp), %xmm0
	movsd	%xmm0, \dst+128(%rsp)
	movsd	\dst+80(%rsp), %xmm0
	mulsd	\dst+24(%rsp), %xmm0
	movsd	%xmm0, \dst+136(%rsp)
	movsd	\dst+64(%rsp), %xmm0
	addsd	\dst+32(%rsp), %xmm0
	mulsd	\dst+8(%rsp), %xmm0
	movsd	%xmm0, \dst+144(%rsp)
.endm

# Star-state flux for side block Xb with wave speed at frame slot Sv.
.macro STAR Xb, Sv
	movsd	\Sv(%rsp), %xmm2		# S
	movapd	%xmm2, %xmm3
	subsd	\Xb+8(%rsp), %xmm3		# S - u
	subsd	QS(%rsp), %xmm2			# S - qs
	divsd	%xmm2, %xmm3			# r = (S-u)/(S-qs)
	movsd	PS(%rsp), %xmm4
	mulsd	QS(%rsp), %xmm4			# ps*qs
	movsd	\Xb+32(%rsp), %xmm5
	mulsd	\Xb+8(%rsp), %xmm5		# p*u
	subsd	%xmm5, %xmm4
	divsd	%xmm2, %xmm4			# T = (ps qs - p u)/(S-qs)
	movsd	\Sv(%rsp), %xmm0		# S
	# comp 0: star = rho r
	movapd	%xmm3, %xmm5
	mulsd	\Xb+72(%rsp), %xmm5
	subsd	\Xb+72(%rsp), %xmm5
	mulsd	%xmm0, %xmm5
	addsd	\Xb+112(%rsp), %xmm5
	movsd	%xmm5, 0(%r15)
	# comp 1: star = rho r qs
	movapd	%xmm3, %xmm5
	mulsd	\Xb+72(%rsp), %xmm5
	mulsd	QS(%rsp), %xmm5
	subsd	\Xb+80(%rsp), %xmm5
	mulsd	%xmm0, %xmm5
	addsd	\Xb+120(%rsp), %xmm5
	movsd	%xmm5, 8(%r15)
	# comp 2: star = rho v r
	movapd	%xmm3, %xmm5
	mulsd	\Xb+88(%rsp), %xmm5
	subsd	\Xb+88(%rsp), %xmm5
	mulsd	%xmm0, %xmm5
	addsd	\Xb+128(%rsp), %xmm5
	movsd	%xmm5, 16(%r15)
	# comp 3: star = rho w r
	movapd	%xmm3, %xmm5
	mulsd	\Xb+96(%rsp), %xmm5
	subsd	\Xb+96(%rsp), %xmm5
	mulsd	%xmm0, %xmm5
	addsd	\Xb+136(%rsp), %xmm5
	movsd	%xmm5, 24(%r15)
	# comp 4: star = E r + T
	movapd	%xmm3, %xmm5
	mulsd	\Xb+104(%rsp), %xmm5
	addsd	%xmm4, %xmm5
	subsd	\Xb+104(%rsp), %xmm5
	mulsd	%xmm0, %xmm5
	addsd	\Xb+144(%rsp), %xmm5
	movsd	%xmm5, 32(%r15)
.endm

# Copy physical flux of block Xb to output.
.macro COPYPHYS Xb
	xorq	%r9, %r9
.Lcp\@:
	movsd	\Xb+112(%rsp,%r9,1), %xmm0
	movsd	%xmm0, (%r15,%r9,1)
	addq	$8, %r9
	cmpq	$40, %r9
	jb	.Lcp\@
.endm

# Conserved vector of cell at base offset P from %r10, into frame slot D.
.macro CONS P, D
	movsd	(\P)(%r10), %xmm0		# rho
	movsd	%xmm0, \D+0(%rsp)
	movsd	(\P+8)(%r10), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, \D+8(%rsp)
	movsd	(\P+16)(%r10), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	%xmm2, \D+16(%rsp)
	movsd	(\P+24)(%r10), %xmm3
	mulsd	%xmm0, %xmm3
	movsd	%xmm3, \D+24(%rsp)
	movsd	(\P+8)(%r10), %xmm1
	mulsd	%xmm1, %xmm1
	movsd	(\P+16)(%r10), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	movsd	(\P+24)(%r10), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	mulsd	%xmm0, %xmm1
	mulsd	K05(%rip), %xmm1
	addsd	(\P+48)(%r10), %xmm1
	movsd	%xmm1, \D+32(%rsp)
.endm

# ---------------------------------------------------------------------------
# Entry point
#   n=%rdi, q=%rsi, shock=%rdx, hybrid=%rcx, flux=%r8
#   tiny=%xmm0, smalldens=%xmm1, smallpres=%xmm2, cvisc=%xmm3
# ---------------------------------------------------------------------------
spark_faceflux:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$FRAME, %rsp

	movsd	%xmm0, TINY(%rsp)
	movsd	%xmm1, SMALLDENS(%rsp)
	movsd	%xmm2, SMALLPRES(%rsp)
	movsd	%xmm3, CVISC(%rsp)
	movq	%rcx, HYB(%rsp)
	movq	%rdi, %r13			# n
	movq	%rdx, %r14			# shock
	movq	%r8, %r15			# flux output pointer
	leaq	224(%rsi), %rbx			# cell 0 base = q + 7*4*8
	movq	$-1, %r12			# c = -1

.Lcells:
	# r10 = base of cell c
	imulq	$56, %r12, %r10
	addq	%rbx, %r10

	# ---- step 1: flattening coefficient -> COEF, OCOEF ----
	movsd	K1(%rip), %xmm8
	FLAT	-1
	FLAT	0
	FLAT	1
	movsd	%xmm8, COEF(%rsp)
	movsd	K1(%rip), %xmm0
	subsd	%xmm8, %xmm0
	movsd	%xmm0, OCOEF(%rsp)

	# ---- step 2: reconstruction for all 7 variables ----
	xorq	%r8, %r8			# byte offset of variable k
.Lrecon:
	# b1 -> %xmm9
	movsd	OS0(%r10,%r8,1), %xmm5
	movsd	OS1(%r10,%r8,1), %xmm6
	addsd	%xmm6, %xmm6
	subsd	%xmm6, %xmm5
	addsd	OS2(%r10,%r8,1), %xmm5
	mulsd	%xmm5, %xmm5
	mulsd	K1312(%rip), %xmm5
	movsd	OS1(%r10,%r8,1), %xmm6
	mulsd	K4(%rip), %xmm6
	movsd	OS0(%r10,%r8,1), %xmm7
	subsd	%xmm6, %xmm7
	movsd	OS2(%r10,%r8,1), %xmm6
	mulsd	K3(%rip), %xmm6
	addsd	%xmm6, %xmm7
	mulsd	%xmm7, %xmm7
	mulsd	K025(%rip), %xmm7
	addsd	%xmm7, %xmm5
	movapd	%xmm5, %xmm9

	# b2 -> %xmm10
	movsd	OS1(%r10,%r8,1), %xmm5
	movsd	OS2(%r10,%r8,1), %xmm6
	addsd	%xmm6, %xmm6
	subsd	%xmm6, %xmm5
	addsd	OS3(%r10,%r8,1), %xmm5
	mulsd	%xmm5, %xmm5
	mulsd	K1312(%rip), %xmm5
	movsd	OS1(%r10,%r8,1), %xmm6
	subsd	OS3(%r10,%r8,1), %xmm6
	mulsd	%xmm6, %xmm6
	mulsd	K025(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movapd	%xmm5, %xmm10

	# b3 -> %xmm11
	movsd	OS2(%r10,%r8,1), %xmm5
	movsd	OS3(%r10,%r8,1), %xmm6
	addsd	%xmm6, %xmm6
	subsd	%xmm6, %xmm5
	addsd	OS4(%r10,%r8,1), %xmm5
	mulsd	%xmm5, %xmm5
	mulsd	K1312(%rip), %xmm5
	movsd	OS2(%r10,%r8,1), %xmm6
	mulsd	K3(%rip), %xmm6
	movsd	OS3(%r10,%r8,1), %xmm7
	mulsd	K4(%rip), %xmm7
	subsd	%xmm7, %xmm6
	addsd	OS4(%r10,%r8,1), %xmm6
	mulsd	%xmm6, %xmm6
	mulsd	K025(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movapd	%xmm5, %xmm11

	# tau = |b1 - b3| -> %xmm12
	movapd	%xmm9, %xmm12
	subsd	%xmm11, %xmm12
	andpd	ABSMASK(%rip), %xmm12

	# c1 -> %xmm13, c2 -> %xmm14, c3 -> %xmm15
	movapd	%xmm12, %xmm13
	movapd	%xmm9, %xmm0
	addsd	K1E36(%rip), %xmm0
	divsd	%xmm0, %xmm13
	addsd	K1(%rip), %xmm13
	movapd	%xmm12, %xmm14
	movapd	%xmm10, %xmm0
	addsd	K1E36(%rip), %xmm0
	divsd	%xmm0, %xmm14
	addsd	K1(%rip), %xmm14
	movapd	%xmm12, %xmm15
	movapd	%xmm11, %xmm0
	addsd	K1E36(%rip), %xmm0
	divsd	%xmm0, %xmm15
	addsd	K1(%rip), %xmm15

	# right weights: wR0=0.1c1 (%xmm5), wR1=0.6c2 (%xmm6), wR2=0.3c3 (%xmm7), sumR (%xmm8)
	movapd	%xmm13, %xmm5
	mulsd	K01(%rip), %xmm5
	movapd	%xmm14, %xmm6
	mulsd	K06(%rip), %xmm6
	movapd	%xmm15, %xmm7
	mulsd	K03(%rip), %xmm7
	movapd	%xmm5, %xmm8
	addsd	%xmm6, %xmm8
	addsd	%xmm7, %xmm8
	# left weights: wL0=0.3c1 (%xmm9), wL1=0.6c2 (%xmm10), wL2=0.1c3 (%xmm11), sumL (%xmm12)
	movapd	%xmm13, %xmm9
	mulsd	K03(%rip), %xmm9
	movapd	%xmm14, %xmm10
	mulsd	K06(%rip), %xmm10
	movapd	%xmm15, %xmm11
	mulsd	K01(%rip), %xmm11
	movapd	%xmm9, %xmm12
	addsd	%xmm10, %xmm12
	addsd	%xmm11, %xmm12

	# right face value accR -> %xmm13
	movsd	OS0(%r10,%r8,1), %xmm0
	addsd	%xmm0, %xmm0			# 2 s0
	movsd	OS1(%r10,%r8,1), %xmm1
	mulsd	K7(%rip), %xmm1			# 7 s1
	subsd	%xmm1, %xmm0
	movsd	OS2(%r10,%r8,1), %xmm1
	mulsd	K11(%rip), %xmm1		# 11 s2
	addsd	%xmm1, %xmm0
	divsd	K6(%rip), %xmm0			# r0
	mulsd	%xmm5, %xmm0
	movapd	%xmm0, %xmm13
	movsd	OS2(%r10,%r8,1), %xmm0
	mulsd	K5(%rip), %xmm0			# 5 s2
	movsd	OS1(%r10,%r8,1), %xmm1
	subsd	%xmm1, %xmm0			# 5 s2 - s1
	movsd	OS3(%r10,%r8,1), %xmm1
	addsd	%xmm1, %xmm1			# 2 s3
	addsd	%xmm1, %xmm0
	divsd	K6(%rip), %xmm0			# r1
	mulsd	%xmm6, %xmm0
	addsd	%xmm0, %xmm13
	movsd	OS2(%r10,%r8,1), %xmm0
	addsd	%xmm0, %xmm0			# 2 s2
	movsd	OS3(%r10,%r8,1), %xmm1
	mulsd	K5(%rip), %xmm1			# 5 s3
	addsd	%xmm1, %xmm0
	subsd	OS4(%r10,%r8,1), %xmm0		# - s4
	divsd	K6(%rip), %xmm0			# r2
	mulsd	%xmm7, %xmm0
	addsd	%xmm0, %xmm13
	divsd	%xmm8, %xmm13			# R (normalised)

	# left face value accL -> %xmm14
	movsd	OS1(%r10,%r8,1), %xmm0
	mulsd	K5(%rip), %xmm0			# 5 s1
	movsd	OS0(%r10,%r8,1), %xmm1
	subsd	%xmm1, %xmm0			# 5 s1 - s0
	movsd	OS2(%r10,%r8,1), %xmm1
	addsd	%xmm1, %xmm1			# 2 s2
	addsd	%xmm1, %xmm0
	divsd	K6(%rip), %xmm0			# l0
	mulsd	%xmm9, %xmm0
	movapd	%xmm0, %xmm14
	movsd	OS2(%r10,%r8,1), %xmm0
	mulsd	K5(%rip), %xmm0			# 5 s2
	movsd	OS1(%r10,%r8,1), %xmm1
	addsd	%xmm1, %xmm1			# 2 s1
	addsd	%xmm1, %xmm0
	subsd	OS3(%r10,%r8,1), %xmm0		# - s3
	divsd	K6(%rip), %xmm0			# l1
	mulsd	%xmm10, %xmm0
	addsd	%xmm0, %xmm14
	movsd	OS2(%r10,%r8,1), %xmm0
	mulsd	K11(%rip), %xmm0		# 11 s2
	movsd	OS3(%r10,%r8,1), %xmm1
	mulsd	K7(%rip), %xmm1			# 7 s3
	subsd	%xmm1, %xmm0
	movsd	OS4(%r10,%r8,1), %xmm1
	addsd	%xmm1, %xmm1			# 2 s4
	addsd	%xmm1, %xmm0
	divsd	K6(%rip), %xmm0			# l2
	mulsd	%xmm11, %xmm0
	addsd	%xmm0, %xmm14
	divsd	%xmm12, %xmm14			# L (normalised)

	# mix with cell value, then monotonicity check
	movsd	OS2(%r10,%r8,1), %xmm2		# s2
	mulsd	COEF(%rsp), %xmm13
	movapd	%xmm2, %xmm0
	mulsd	OCOEF(%rsp), %xmm0
	addsd	%xmm0, %xmm13
	mulsd	COEF(%rsp), %xmm14
	movapd	%xmm2, %xmm0
	mulsd	OCOEF(%rsp), %xmm0
	addsd	%xmm0, %xmm14
	movapd	%xmm13, %xmm0
	subsd	%xmm2, %xmm0			# R - s2
	movapd	%xmm2, %xmm1
	subsd	%xmm14, %xmm1			# s2 - L
	mulsd	%xmm1, %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	ja	.Lkeep
	movapd	%xmm2, %xmm13
	movapd	%xmm2, %xmm14
.Lkeep:
	movsd	%xmm13, CUR_R(%rsp,%r8,1)
	movsd	%xmm14, CUR_L(%rsp,%r8,1)

	addq	$8, %r8
	cmpq	$56, %r8
	jb	.Lrecon

	# density / pressure floors on both face states
	movsd	CUR_R+0(%rsp), %xmm1
	maxsd	SMALLDENS(%rsp), %xmm1
	movsd	%xmm1, CUR_R+0(%rsp)
	movsd	CUR_R+32(%rsp), %xmm1
	maxsd	SMALLPRES(%rsp), %xmm1
	movsd	%xmm1, CUR_R+32(%rsp)
	movsd	CUR_L+0(%rsp), %xmm1
	maxsd	SMALLDENS(%rsp), %xmm1
	movsd	%xmm1, CUR_L+0(%rsp)
	movsd	CUR_L+32(%rsp), %xmm1
	maxsd	SMALLPRES(%rsp), %xmm1
	movsd	%xmm1, CUR_L+32(%rsp)

	# ---- steps 3 and 4: face flux for face f = c (only when c >= 0) ----
	cmpq	$0, %r12
	jl	.Lskipface

	ZCHK	PREV_R+0(%rsp)
	ZCHK	PREV_R+32(%rsp)
	ZCHK	CUR_L+0(%rsp)
	ZCHK	CUR_L+32(%rsp)

	SIDE	PREV_R, LB			# left  state
	SIDE	CUR_L, RB			# right state

	# SL = min(uL - cL, uR - cR)
	movsd	LB+8(%rsp), %xmm0
	subsd	LB+56(%rsp), %xmm0
	movsd	RB+8(%rsp), %xmm1
	subsd	RB+56(%rsp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	%xmm0, SLS(%rsp)
	# SR = max(uL + cL, uR + cR)
	movsd	LB+8(%rsp), %xmm0
	addsd	LB+56(%rsp), %xmm0
	movsd	RB+8(%rsp), %xmm1
	addsd	RB+56(%rsp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, SRS(%rsp)

	cmpq	$0, HYB(%rsp)
	je	.Lnonhyb
	cmpq	$0, (%r14,%r12,8)		# shock[f]   (cell f-1)
	jne	.Lhyb
	cmpq	$0, 8(%r14,%r12,8)		# shock[f+1] (cell f)
	je	.Lnonhyb

.Lhyb:
	movsd	SLS(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jbe	.Lhyb_notL
	COPYPHYS LB
	jmp	.Lvisc
.Lhyb_notL:
	movsd	SRS(%rsp), %xmm0
	ucomisd	%xmm1, %xmm0
	jae	.Lhyb_mix
	COPYPHYS RB
	jmp	.Lvisc
.Lhyb_mix:
	movsd	SRS(%rsp), %xmm0
	mulsd	SLS(%rsp), %xmm0
	movsd	%xmm0, SRSL(%rsp)
	movsd	SRS(%rsp), %xmm0
	subsd	SLS(%rsp), %xmm0
	movsd	%xmm0, DEN(%rsp)
	xorq	%r9, %r9
.Lhyb_loop:
	movsd	SRS(%rsp), %xmm0
	mulsd	LB+112(%rsp,%r9,1), %xmm0	# SR * physL_i
	movsd	SLS(%rsp), %xmm1
	mulsd	RB+112(%rsp,%r9,1), %xmm1	# SL * physR_i
	subsd	%xmm1, %xmm0
	movsd	RB+72(%rsp,%r9,1), %xmm2
	subsd	LB+72(%rsp,%r9,1), %xmm2	# consR_i - consL_i
	mulsd	SRSL(%rsp), %xmm2
	addsd	%xmm2, %xmm0
	divsd	DEN(%rsp), %xmm0
	movsd	%xmm0, (%r15,%r9,1)
	addq	$8, %r9
	cmpq	$40, %r9
	jb	.Lhyb_loop
	jmp	.Lvisc

.Lnonhyb:
	movsd	SLS(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jb	.Lnh_notL
	COPYPHYS LB
	jmp	.Lvisc
.Lnh_notL:
	# x1 = SR - uR (%xmm0), x2 = SL - uL (%xmm1)
	movsd	SRS(%rsp), %xmm0
	subsd	RB+8(%rsp), %xmm0
	movsd	SLS(%rsp), %xmm1
	subsd	LB+8(%rsp), %xmm1
	# num = rhoR uR x1 - rhoL uL x2 + pL - pR
	movsd	RB+80(%rsp), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	LB+80(%rsp), %xmm3
	mulsd	%xmm1, %xmm3
	subsd	%xmm3, %xmm2
	addsd	LB+32(%rsp), %xmm2
	subsd	RB+32(%rsp), %xmm2
	# den = rhoR x1 - rhoL x2
	movsd	RB+0(%rsp), %xmm3
	mulsd	%xmm0, %xmm3
	movsd	LB+0(%rsp), %xmm4
	mulsd	%xmm1, %xmm4
	subsd	%xmm4, %xmm3
	divsd	%xmm3, %xmm2			# qs
	movsd	%xmm2, QS(%rsp)
	# ps = rhoL x2 (qs - uL) + pL
	movsd	LB+0(%rsp), %xmm4
	mulsd	%xmm1, %xmm4
	movapd	%xmm2, %xmm5
	subsd	LB+8(%rsp), %xmm5
	mulsd	%xmm5, %xmm4
	addsd	LB+32(%rsp), %xmm4
	movsd	%xmm4, PS(%rsp)

	movsd	QS(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jb	.Lnh_notqs
	STAR	LB, SLS				# qs >= 0: left star
	jmp	.Lvisc
.Lnh_notqs:
	movsd	SRS(%rsp), %xmm0
	ucomisd	%xmm1, %xmm0
	jb	.Lnh_physR			# SR < 0: right physical flux
	STAR	RB, SRS				# right star
	jmp	.Lvisc
.Lnh_physR:
	COPYPHYS RB
	jmp	.Lvisc

.Lzero:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, 0(%r15)
	movsd	%xmm0, 8(%r15)
	movsd	%xmm0, 16(%r15)
	movsd	%xmm0, 24(%r15)
	movsd	%xmm0, 32(%r15)

.Lvisc:
	# nu = cvisc * max(uA - uB, 0), A = cell c-1, B = cell c
	movsd	-48(%r10), %xmm0		# uA
	subsd	8(%r10), %xmm0			# uA - uB
	maxsd	KZERO(%rip), %xmm0
	mulsd	CVISC(%rsp), %xmm0
	movsd	%xmm0, NU(%rsp)
	CONS	-56, VA
	CONS	0, VB
	xorq	%r9, %r9
.Lviscloop:
	movsd	VA(%rsp,%r9,1), %xmm0
	subsd	VB(%rsp,%r9,1), %xmm0
	mulsd	NU(%rsp), %xmm0
	addsd	(%r15,%r9,1), %xmm0
	movsd	%xmm0, (%r15,%r9,1)
	addq	$8, %r9
	cmpq	$40, %r9
	jb	.Lviscloop

	addq	$40, %r15			# next face

.Lskipface:
	# copy right-face state of cell c into PREV_R for face c+1
	xorq	%r8, %r8
.Lcopy:
	movsd	CUR_R(%rsp,%r8,1), %xmm0
	movsd	%xmm0, PREV_R(%rsp,%r8,1)
	addq	$8, %r8
	cmpq	$56, %r8
	jb	.Lcopy

	incq	%r12
	cmpq	%r13, %r12
	jle	.Lcells

	addq	$FRAME, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	spark_faceflux, .-spark_faceflux

# ---------------------------------------------------------------------------
# Constants
# ---------------------------------------------------------------------------
	.section .rodata
	.align 16
ABSMASK:
	.quad	0x7fffffffffffffff, 0x7fffffffffffffff
	.align 8
K1:	.double 1.0
KZERO:	.double 0.0
K05:	.double 0.5
K025:	.double 0.25
K085:	.double 0.85
K075:	.double 0.75
KD1:	.double 0.0999999999999999778	# 0.85 - 0.75 in double precision
K1312:	.double 1.0833333333333333	# 13/12
K3:	.double 3.0
K4:	.double 4.0
K5:	.double 5.0
K6:	.double 6.0
K7:	.double 7.0
K11:	.double 11.0
K01:	.double 0.1
K03:	.double 0.3
K06:	.double 0.6
K1E36:	.double 1e-36
K1EM99:	.double 1e-99

	.section .note.GNU-stack,"",@progbits
