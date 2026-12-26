/*
 * ni_flattening.S
 *
 * void ni_flattening(long n, const double *q, double *flat);
 *
 * q holds the state of the n+4 cells -2 .. n+1, 7 doubles per cell
 * (density, ux, uy, uz, pressure, gamma, internal energy).  With
 *
 *     addr(cell j, field v) = q + 56*j + 112 + 8*v
 *
 * the values used here are
 *
 *     u(j)     = q + 56*j + 120     (x-velocity)
 *     p(j)     = q + 56*j + 144     (pressure)
 *     gamma(j) = q + 56*j + 152     (adiabatic index)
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
 *     flat[i] = min(1, f)   == f, because 0 <= a <= 1 and
 *                                        min(1, .) <= 1, so f <= 1.
 *
 * Implementation: two cells are processed per loop iteration with SSE2/AVX
 * packed arithmetic (lane 0 = cell c, lane 1 = cell c+1), and a scalar tail
 * handles the last cell when n is odd.  All loads stay inside the guard
 * cells -2 .. n+1.  Memory operands of the arithmetic instructions are kept
 * in the leftmost source position (constants are first moved into a register
 * when they are the minuend), which avoids GAS's "operand size mismatch"
 * diagnostic on instructions such as vsubpd/vsubsd.
 *
 * Uses SSE2 + AVX, no AVX-512, no calls.
 */

	.file	"ni_flattening.S"

	.text
	.globl	ni_flattening
	.p2align	4
	.type	ni_flattening, @function
ni_flattening:
	# System V: %rdi = n, %rsi = q, %rdx = flat
	movq	%rdi, %r9		# r9 = n
	movq	%rdi, %rcx
	shrq	%rcx			# rcx = n/2 (number of 2-cell blocks)
	jz	.Ltail

	movq	%rsi, %rax		# rax = q + 56*c
	movq	%rdx, %r8		# r8  = &flat[2*c]

	.p2align	4
.Lloop:
	# ---- gather the stencil: lane 0 = cell c, lane 1 = cell c+1 ------
	vmovsd	32(%rax), %xmm0
	vmovhpd	88(%rax), %xmm0, %xmm0		# [p(c-2), p(c-1)] = p[i-2]

	vmovsd	88(%rax), %xmm1
	vmovhpd	144(%rax), %xmm1, %xmm1		# [p(c-1), p(c)  ] = p[i-1]

	vmovsd	144(%rax), %xmm2
	vmovhpd	200(%rax), %xmm2, %xmm2		# [p(c),   p(c+1)] = p[i]

	vmovsd	200(%rax), %xmm3
	vmovhpd	256(%rax), %xmm3, %xmm3		# [p(c+1), p(c+2)] = p[i+1]

	vmovsd	256(%rax), %xmm4
	vmovhpd	312(%rax), %xmm4, %xmm4		# [p(c+2), p(c+3)] = p[i+2]

	vmovsd	152(%rax), %xmm5
	vmovhpd	208(%rax), %xmm5, %xmm5		# [gamma(c), gamma(c+1)]

	vmovsd	120(%rax), %xmm6
	vmovhpd	176(%rax), %xmm6, %xmm6		# [u(c), u(c+1)]   = u[i]

	vmovsd	176(%rax), %xmm7
	vmovhpd	232(%rax), %xmm7, %xmm7		# [u(c+1), u(c+2)] = u[i+1]

	# ---- d1 = |p[i+1] - p[i-1]| --------------------------------------
	vsubpd	%xmm1, %xmm3, %xmm3		# p[i+1] - p[i-1]
	vandpd	.Lc_abs(%rip), %xmm3, %xmm3	# |d1|

	# ---- d2 = |p[i+2] - p[i-2]| --------------------------------------
	vsubpd	%xmm0, %xmm4, %xmm4		# p[i+2] - p[i-2]
	vandpd	.Lc_abs(%rip), %xmm4, %xmm4	# |d2|

	# ---- b = d1 / max(d2, 1e-99) -------------------------------------
	vmaxpd	.Lc_tiny(%rip), %xmm4, %xmm4	# den = max(d2, 1e-99)
	vdivpd	%xmm4, %xmm3, %xmm1		# b   = d1 / den

	# ---- a = max(0, min(1, (0.85 - b)/0.10)) -------------------------
	vmovupd	.Lc_085(%rip), %xmm4		# 0.85
	vsubpd	%xmm1, %xmm4, %xmm4		# 0.85 - b
	vmovupd	.Lc_010(%rip), %xmm0		# 0.10
	vdivpd	%xmm0, %xmm4, %xmm4		# (0.85 - b) / 0.10
	vminpd	.Lc_one(%rip), %xmm4, %xmm4	# min(1, .)
	vmaxpd	.Lc_zero(%rip), %xmm4, %xmm4	# a = max(0, .)

	# ---- m = min(1, (0.75 - z)/0.50) with z = d1/(gamma*p) -----------
	vmulpd	%xmm2, %xmm5, %xmm0		# gamma * p
	vdivpd	%xmm0, %xmm3, %xmm0		# z = d1 / (gamma * p)
	vmovupd	.Lc_075(%rip), %xmm1
	vsubpd	%xmm0, %xmm1, %xmm1		# 0.75 - z
	vmovupd	.Lc_050(%rip), %xmm2		# 0.50
	vdivpd	%xmm2, %xmm1, %xmm1		# (0.75 - z) / 0.50
	vminpd	.Lc_one(%rip), %xmm1, %xmm1	# min(1, .)  -> m

	# ---- f = max(a, m) -----------------------------------------------
	vmaxpd	%xmm4, %xmm1, %xmm1		# f = max(a, m)

	# ---- select 1.0 unless u[i+1] < u[i] -----------------------------
	vcmppd	$1, %xmm6, %xmm7, %xmm5		# mask = (u[i+1] < u[i]), NaN -> false
	vandpd	%xmm5, %xmm1, %xmm1		# f & mask
	vandnpd	.Lc_one(%rip), %xmm5, %xmm2	# (~mask) & 1.0
	vorpd	%xmm2, %xmm1, %xmm1
	vmovupd	%xmm1, (%r8)			# flat[i], flat[i+1]

	addq	$112, %rax			# 2 cells * 56 bytes
	addq	$16, %r8			# 2 doubles
	decq	%rcx
	jnz	.Lloop

.Ltail:
	testb	$1, %r9b			# n odd ?
	jz	.Ldone

	# ---- scalar treatment of the last cell i = n-1 --------------------
	leaq	-1(%r9), %rcx			# rcx = n-1
	imulq	$56, %rcx, %rax			# 56*(n-1)
	addq	%rsi, %rax			# rax = q + 56*(n-1)
	leaq	-8(%rdx, %r9, 8), %r10		# r10 = &flat[n-1]

	vmovsd	200(%rax), %xmm0		# p[i+1]
	vmovsd	88(%rax), %xmm1			# p[i-1]
	vsubsd	%xmm1, %xmm0, %xmm0		# p[i+1] - p[i-1]
	vandpd	.Lc_abs(%rip), %xmm0, %xmm0	# d1

	vmovsd	256(%rax), %xmm2		# p[i+2]
	vmovsd	32(%rax), %xmm3			# p[i-2]
	vsubsd	%xmm3, %xmm2, %xmm2		# p[i+2] - p[i-2]
	vandpd	.Lc_abs(%rip), %xmm2, %xmm2	# d2

	vmaxsd	.Lc_tiny(%rip), %xmm2, %xmm2	# den = max(d2, 1e-99)
	vdivsd	%xmm2, %xmm0, %xmm1		# b = d1 / den

	vmovsd	.Lc_085(%rip), %xmm4
	vsubsd	%xmm1, %xmm4, %xmm4		# 0.85 - b
	vmovsd	.Lc_010(%rip), %xmm5
	vdivsd	%xmm5, %xmm4, %xmm4		# (0.85 - b) / 0.10
	vminsd	.Lc_one(%rip), %xmm4, %xmm4
	vmaxsd	.Lc_zero(%rip), %xmm4, %xmm4	# a

	vmovsd	144(%rax), %xmm6		# p[i]
	vmovsd	152(%rax), %xmm7		# gamma[i]
	vmulsd	%xmm7, %xmm6, %xmm6		# gamma * p
	vdivsd	%xmm6, %xmm0, %xmm6		# z = d1 / (gamma * p)

	vmovsd	.Lc_075(%rip), %xmm8
	vsubsd	%xmm6, %xmm8, %xmm8		# 0.75 - z
	vmovsd	.Lc_050(%rip), %xmm9
	vdivsd	%xmm9, %xmm8, %xmm8		# (0.75 - z) / 0.50
	vminsd	.Lc_one(%rip), %xmm8, %xmm8
	vmaxsd	%xmm4, %xmm8, %xmm8		# f = max(a, min(1, .))

	vmovsd	120(%rax), %xmm10		# u[i]
	vmovsd	176(%rax), %xmm11		# u[i+1]
	vcomisd	%xmm10, %xmm11			# compare u[i+1] ? u[i]
	jp	.Lset1				# unordered (NaN) -> 1.0
	jae	.Lset1				# not (u[i+1] < u[i]) -> 1.0
	vmovsd	%xmm8, (%r10)
	jmp	.Ldone
.Lset1:
	vmovsd	.Lc_one(%rip), %xmm12
	vmovsd	%xmm12, (%r10)

.Ldone:
	ret
	.size	ni_flattening, .-ni_flattening

	.section	.rodata

	# Each constant is stored twice: the low lane is used by the scalar
	# tail, the pair is used by the packed loop.  32-byte alignment keeps
	# every memory operand of the packed arithmetic instructions aligned.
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
