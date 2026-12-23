/* ni_flattening: x86-64, System V ABI
 *
 * void ni_flattening(long n /* rdi */, const double *q /* rsi */,
 *                    double *flat /* rdx */);
 *
 * Cell i fields are at q[7*(i+2)+v]; during the loop r8 points at
 * &q[7*i+4] (pressure of cell i-2), so:
 *   p[i-2]   :   0(r8)
 *   p[i-1]   :  56(r8)
 *   u[i]     :  88(r8)
 *   p[i]     : 112(r8)
 *   gamma[i] : 120(r8)
 *   u[i+1]   : 144(r8)
 *   p[i+1]   : 168(r8)
 *   p[i+2]   : 224(r8)
 */
	.text
	.globl	ni_flattening
	.type	ni_flattening, @function
ni_flattening:
	testq	%rdi, %rdi
	jle	.Lret

	/* Hoist constants into registers (all xmm are caller-saved). */
	movsd	.LC_abs(%rip), %xmm8		# 0x7fff...  abs() mask
	movsd	.LC_one(%rip), %xmm9		# 1.0
	xorpd	%xmm10, %xmm10			# 0.0
	movsd	.LC_085(%rip), %xmm11		# 0.85
	movsd	.LC_01(%rip), %xmm12		# 0.10
	movsd	.LC_075(%rip), %xmm13		# 0.75
	movsd	.LC_05(%rip), %xmm14		# 0.50
	movsd	.LC_tiny(%rip), %xmm15		# 1e-99

	leaq	32(%rsi), %r8			# &q[7*i+4] for i = 0
	xorl	%ecx, %ecx			# i = 0

	.p2align 4
.Lloop:
	/* d1 = |p[i+1] - p[i-1]| */
	movsd	168(%r8), %xmm0
	subsd	56(%r8), %xmm0
	andpd	%xmm8, %xmm0			# d1

	/* d2 = max(|p[i+2] - p[i-2]|, 1e-99) */
	movsd	224(%r8), %xmm1
	subsd	(%r8), %xmm1
	andpd	%xmm8, %xmm1
	maxsd	%xmm15, %xmm1			# d2

	/* b = d1 / d2 */
	movapd	%xmm0, %xmm2			# keep d1
	divsd	%xmm1, %xmm0			# b

	/* z = d1 / (gamma[i] * p[i]) */
	movsd	112(%r8), %xmm3
	mulsd	120(%r8), %xmm3			# p[i] * gamma[i]
	movapd	%xmm2, %xmm4
	divsd	%xmm3, %xmm4			# z

	/* a = max(0, min(1, (0.85 - b)/0.10)) */
	movapd	%xmm11, %xmm5
	subsd	%xmm0, %xmm5
	divsd	%xmm12, %xmm5
	minsd	%xmm9, %xmm5
	maxsd	%xmm10, %xmm5			# a

	/* t = max(a, min(1, (0.75 - z)/0.50)) */
	movapd	%xmm13, %xmm6
	subsd	%xmm4, %xmm6
	divsd	%xmm14, %xmm6
	minsd	%xmm9, %xmm6
	maxsd	%xmm5, %xmm6			# t

	/* mask = (u[i+1] < u[i]) ? all-ones : 0 */
	movsd	144(%r8), %xmm7			# u[i+1]
	cmpltsd	88(%r8), %xmm7			# compare vs u[i]

	/* f = mask ? t : 1.0  (branchless blend) */
	movapd	%xmm7, %xmm0
	andpd	%xmm6, %xmm0			# mask & t
	andnpd	%xmm9, %xmm7			# ~mask & 1.0
	orpd	%xmm7, %xmm0			# f

	/* flat[i] = min(1, f) */
	minsd	%xmm9, %xmm0
	movsd	%xmm0, (%rdx)

	addq	$56, %r8
	addq	$8, %rdx
	incq	%rcx
	cmpq	%rdi, %rcx
	jl	.Lloop

.Lret:
	ret
	.size	ni_flattening, .-ni_flattening

	.section	.rodata.cst8, "aM", @progbits, 8
	.align 8
.LC_abs:
	.quad	0x7fffffffffffffff
.LC_one:
	.double	1.0
.LC_085:
	.double	0.85
.LC_01:
	.double	0.1
.LC_075:
	.double	0.75
.LC_05:
	.double	0.5
.LC_tiny:
	.double	1e-99

	.section	.note.GNU-stack, "", @progbits
