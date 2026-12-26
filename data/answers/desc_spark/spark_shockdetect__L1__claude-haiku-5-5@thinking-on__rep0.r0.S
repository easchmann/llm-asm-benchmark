/*
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 * System V AMD64: rdi = n, rsi = q, xmm0 = tiny, rdx = shock.
 *
 * Cell j (j = -1..n) starts at q + 56*(j+1). Field offsets within a cell:
 *   0 rho, 8 u, 16 v, 24 w, 32 p, 40 gamma, 48 e.
 *
 * The sound speeds c[j] are computed on the fly and kept in a rolling
 * window (xmm2 = c[i-1], xmm3 = c[i], xmm4 = c[i+1]), so no scratch
 * memory or stack is needed. Scalar SSE2 only; no calls are made.
 */

	.text
	.globl spark_shockdetect
	.type spark_shockdetect, @function

spark_shockdetect:
	testq	%rdi, %rdi
	jle	.Lret

	movsd	.LChalf(%rip), %xmm9		# 0.5
	movsd	.LCnegtenth(%rip), %xmm11	# -0.1
	movapd	.LCabs(%rip), %xmm12		# sign-bit clear mask

	# xmm2 = c[-1] = sqrt(gamma*p / max(rho,tiny)) at q
	movsd	40(%rsi), %xmm2
	mulsd	32(%rsi), %xmm2
	movsd	(%rsi), %xmm5
	maxsd	%xmm0, %xmm5
	divsd	%xmm5, %xmm2
	sqrtsd	%xmm2, %xmm2

	# xmm3 = c[0] at q+56
	movsd	96(%rsi), %xmm3
	mulsd	88(%rsi), %xmm3
	movsd	56(%rsi), %xmm5
	maxsd	%xmm0, %xmm5
	divsd	%xmm5, %xmm3
	sqrtsd	%xmm3, %xmm3

	movq	%rsi, %r8			# r8 -> cell i-1 (i = 0 initially)

.Lloop:
	# xmm4 = c[i+1] at r8+112
	movsd	152(%r8), %xmm4			# gamma[i+1]
	mulsd	144(%r8), %xmm4			# * p[i+1]
	movsd	112(%r8), %xmm5			# rho[i+1]
	maxsd	%xmm0, %xmm5
	divsd	%xmm5, %xmm4
	sqrtsd	%xmm4, %xmm4

	# cmin = min(c[i-1], c[i], c[i+1]) -> xmm6
	movapd	%xmm2, %xmm6
	minsd	%xmm3, %xmm6
	minsd	%xmm4, %xmm6

	# pmin = min(p[i-1], p[i], p[i+1]) -> xmm7
	movsd	32(%r8), %xmm7
	minsd	88(%r8), %xmm7
	minsd	144(%r8), %xmm7

	# div = 0.5*(u[i+1] - u[i-1]) -> xmm8
	movsd	120(%r8), %xmm8
	subsd	8(%r8), %xmm8
	mulsd	%xmm9, %xmm8

	# grad = |0.5*(p[i+1] - p[i-1])| -> xmm10
	movsd	144(%r8), %xmm10
	subsd	32(%r8), %xmm10
	mulsd	%xmm9, %xmm10
	andpd	%xmm12, %xmm10

	# xmm7 = 0.5*pmin
	mulsd	%xmm9, %xmm7

	# cond1: grad >= 0.5*pmin
	ucomisd	%xmm7, %xmm10
	setae	%r10b

	# cond2: -(0.1*cmin) >= div   ((-0.1)*cmin is exactly -(0.1*cmin))
	mulsd	%xmm11, %xmm6
	ucomisd	%xmm8, %xmm6
	setae	%r11b

	andb	%r10b, %r11b
	movzbq	%r11b, %r11
	movq	%r11, (%rdx)

	# roll the sound-speed window and advance
	movapd	%xmm3, %xmm2
	movapd	%xmm4, %xmm3
	addq	$56, %r8
	addq	$8, %rdx
	decq	%rdi
	jnz	.Lloop

.Lret:
	ret

	.size	spark_shockdetect, .-spark_shockdetect

	.section .rodata
	.p2align 4
.LChalf:
	.double	0.5
.LCnegtenth:
	.double	-0.1
	.p2align 4
.LCabs:
	.quad	0x7fffffffffffffff, 0x7fffffffffffffff

	.section .note.GNU-stack,"",@progbits
