/*
 * ni_flattening.S
 *
 * void ni_flattening(long n, const double *q, double *flat);
 *
 * q holds 7 doubles per cell (density, ux, uy, uz, pressure, gamma, internal
 * energy) for cells -2 .. n+1; cell j lives at q + 56*j, so
 *
 *     u(j)      = q + 56*j + 120     (x-velocity)
 *     p(j)      = q + 56*j + 144     (pressure)
 *     gamma(j)  = q + 56*j + 152
 *
 * For every i = 0 .. n-1:
 *     d1 = |p[i+1] - p[i-1]|
 *     d2 = |p[i+2] - p[i-2]|
 *     b  = d1 / max(d2, 1e-99)
 *     z  = d1 / (gamma[i] * p[i])
 *     a  = max(0, min(1, (0.85 - b)/0.10))
 *     f  = 1
 *     if u[i+1] < u[i]:
 *         f = max(a, min(1, (0.75 - z)/0.50))
 *     flat[i] = min(1, f)        (always == f, since a <= 1 and the second
 *                                 argument of the max is <= 1)
 *
 * The body processes two cells per iteration using SSE2/AVX packed
 * arithmetic; a scalar epilogue handles the remaining cell when n is odd.
 * Every load/store stays inside the guard cells (cells -2 .. n+1).
 *
 * Uses: SSE2, AVX  (no AVX-512), no calls.
 */

	.file	"ni_flattening.S"
	.text
	.globl	ni_flattening
	.p2align	4
	.type	ni_flattening, @function
ni_flattening:
	# %rdi = n, %rsi = q, %rdx = flat
	movq	%rdi, %r9		# r9 = n
	movq	%rdi, %rcx
	shrq	%rcx			# rcx = n / 2 (number of 2-cell blocks)
	jz	.Ltail

	movq	%rsi, %rax		# rax = q + 56*i0  (block base)
	movq	%rdx, %r8		# r8  = flat + 2*i0

	.p2align	4
.Lloop:
	# ---------- load the state (lane 0 = cell i0, lane 1 = cell i0+1) ----
	vmovsd	32(%rax), %xmm0
	vmovhpd	88(%rax), %xmm0, %xmm0		# [p(i0-2), p(i0-1)]

	vmovsd	88(%rax), %xmm1
	vmovhpd	144(%rax), %xmm1, %xmm1		# [p(i0-1), p(i0)   ]

	vmovsd	144(%rax), %xmm2
	vmovhpd	200(%rax), %xmm2, %xmm2		# [p(i0),   p(i0+1) ]

	vmovsd	200(%rax), %xmm3
	vmovhpd	256(%rax), %xmm3, %xmm3		# [p(i0+1), p(i0+2) ]

	vmovsd	256(%rax), %xmm4
	vmovhpd	312(%rax), %xmm4, %xmm4		# [p(i0+2), p(i0+3) ]

	vmovsd	152(%rax), %xmm5
	vmovhpd	208(%rax), %xmm5, %xmm5		# [gamma(i0), gamma(i0+1)]

	vmovsd	120(%rax), %xmm6
	vmovhpd	176(%rax), %xmm6, %xmm6		# [u(i0),   u(i0+1)]

	vmovsd	176(%rax), %xmm7
	vmovhpd	232(%rax), %xmm7, %xmm7		# [u(i0+1), u(i0+2)]

	# ---------- d1, d2 ------------------------------------------------
	vsubpd	%xmm1, %xmm3, %xmm8		# d1 = p[i+1] - p[i-1]
	vandpd	.Lc_abs(%rip), %xmm8, %xmm8	# |d1|

	vsubpd	%xmm0, %xmm4, %xmm9		# d2 = p[i+2] - p[i-2]
	vandpd	.Lc_abs(%rip), %xmm9, %xmm9	# |d2|

	# ---------- b = d1 / max(d2, 1e-99) -------------------------------
	vmaxpd	.Lc_tiny(%rip), %xmm9, %xmm9	# den = max(d2, 1e-99)
	vdivpd	%xmm9, %xmm8, %xmm10		# b   = d1 / den

	# ---------- a = max(0, min(1, (0.85 - b)/0.10)) -------------------
	vsubpd	%xmm10, .Lc_085(%rip), %xmm11	# 0.85 - b
	vdivpd	.Lc_010(%rip), %xmm11, %xmm11	# / 0.10
	vminpd	.Lc_one(%rip), %xmm11, %xmm11	# min(1, .)
	vmaxpd	.Lc_zero(%rip), %xmm11, %xmm11	# max(0, .)   -> a

	# ---------- z = d1 / (gamma * p);  m = min(1, (0.75-z)/0.50) ------
	vmulpd	%xmm2, %xmm5, %xmm12		# gamma * p
	vdivpd	%xmm12, %xmm8, %xmm12		# z = d1 / (gamma*p)

	vsubpd	%xmm12, .Lc_075(%rip), %xmm13	# 0.75 - z
	vdivpd	.Lc_050(%rip), %xmm13, %xmm13	# / 0.50
	vminpd	.Lc_one(%rip), %xmm13, %xmm13	# min(1, .)    -> m

	# ---------- f = max(a, m) -----------------------------------------
	vmaxpd	%xmm11, %xmm13, %xmm13		# f = max(a, m)

	# ---------- select 1.0 when not (u[i+1] < u[i]) --------------------
	vcmppd	$1, %xmm6, %xmm7, %xmm14	# mask = (u[i+1] < u[i])
	vandpd	%xmm14, %xmm13, %xmm13
	vandnpd	.Lc_one(%rip), %xmm14, %xmm15	# (~mask) & 1.0
	vorpd	%xmm15, %xmm13, %xmm13		# cond ? f : 1.0

	vmovupd	%xmm13, (%r8)			# flat[i0], flat[i0+1]

	addq	$112, %rax			# 2 cells * 56 bytes
	addq	$16, %r8			# 2 doubles
	decq	%rcx
	jnz	.Lloop

.Ltail:
	testb	$1, %r9b			# n odd ?
	jz	.Ldone

	# ---- single remaining cell i = n-1 --------------------------------
	leaq	-1(%r9), %rcx
	imulq	$56, %rcx, %rax			# 56*(n-1)
	addq	%rsi, %rax			# base address of cell i
	leaq	-8(%rdx, %r9, 8), %r10		# &flat[n-1]

	vmovsd	88(%rax), %xmm0			# p[i-1]
	vmovsd	200(%rax), %xmm1		# p[i+1]
	vsubsd	%xmm0, %xmm1, %xmm2		# d1 = p[i+1] - p[i-1]
	vandpd	.Lc_abs(%rip), %xmm2, %xmm2

	vmovsd	32(%rax), %xmm3			# p[i-2]
	vmovsd	256(%rax), %xmm4		# p[i+2]
	vsubsd	%xmm3, %xmm4, %xmm5		# d2 = p[i+2] - p[i-2]
	vandpd	.Lc_abs(%rip), %xmm5, %xmm5

	vmaxsd	.Lc_tiny(%rip), %xmm5, %xmm5	# den = max(d2, 1e-99)
	vdivsd	%xmm5, %xmm2, %xmm6		# b = d1/den

	vsubsd	%xmm6, .Lc_085(%rip), %xmm7	# 0.85 - b
	vdivsd	.Lc_010(%rip), %xmm7, %xmm7	# / 0.10
	vminsd	.Lc_one(%rip), %xmm7, %xmm7	# min(1, .)
	vmaxsd	.Lc_zero(%rip), %xmm7, %xmm7	# a = max(0, .)

	vmovsd	144(%rax), %xmm8		# p[i]
	vmovsd	152(%rax), %xmm9		# gamma[i]
	vmulsd	%xmm8, %xmm9, %xmm8		# gamma * p
	vdivsd	%xmm8, %xmm2, %xmm8		# z = d1 / (gamma*p)

	vsubsd	%xmm8, .Lc_075(%rip), %xmm9	# 0.75 - z
	vdivsd	.Lc_050(%rip), %xmm9, %xmm9	# / 0.50
	vminsd	.Lc_one(%rip), %xmm9, %xmm9	# min(1, .)
	vmaxsd	%xmm7, %xmm9, %xmm9		# f = max(a, .)

	vmovsd	120(%rax), %xmm10		# u[i]
	vmovsd	176(%rax), %xmm11		# u[i+1]
	vcomisd	%xmm10, %xmm11			# compare u[i+1] vs u[i]
	jp	.Lone				# unordered (NaN) -> 1.0
	jae	.Lone				# not (u[i+1] < u[i]) -> 1.0
	vmovsd	%xmm9, (%r10)
	jmp	.Ldone
.Lone:
	vmovsd	.Lc_one(%rip), %xmm12
	vmovsd	%xmm12, (%r10)

.Ldone:
	ret
	.size	ni_flattening, .-ni_flattening

	.section	.rodata

	# Every constant is stored twice so it can be used both as a scalar
	# and as a packed (2 lanes) memory operand.  Blocks are 32-byte aligned.
	.balign	32
.Lc_one:
	.double	1.0
	.double	1.0

	.balign	32
.Lc_zero:
	.double	0.0
	.double	0.0

	.balign	32
.Lc_085:
	.double	0.85
	.double	0.85

	.balign	32
.Lc_010:
	.double	0.10
	.double	0.10

	.balign	32
.Lc_075:
	.double	0.75
	.double	0.75

	.balign	32
.Lc_050:
	.double	0.50
	.double	0.50

	.balign	32
.Lc_tiny:
	.double	1e-99
	.double	1e-99

	.balign	32
.Lc_abs:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff

	.section	.note.GNU-stack,"",@progbits
