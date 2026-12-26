/* spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 * System V ABI: rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 * Cell layout: 7 doubles per cell, Q(i,v) = q[7*(i+1)+v]
 *   offsets within a cell: DENS=0, VELX=8, PRES=32, GAMC=40
 * rax walks q + 56*i, i.e. the base of cell i-1.
 */

	.text
	.globl	spark_shockdetect
	.type	spark_shockdetect, @function
	.p2align	4
spark_shockdetect:
	xorl	%ecx, %ecx			/* i = 0 */
	movq	%rsi, %rax			/* rax -> cell i-1 (q + 56*i) */

	movsd	.Ldblmax(%rip), %xmm10		/* DBL_MAX */
	movsd	.Lhalf(%rip), %xmm11		/* 0.5 */
	movsd	.Ltenth(%rip), %xmm12		/* 0.1 */
	movapd	.Labsmask(%rip), %xmm14		/* clear sign bit */
	movapd	.Lsignmask(%rip), %xmm15	/* flip sign bit  */

	.p2align	4
.Lloop:
	movapd	%xmm10, %xmm2			/* minp = DBL_MAX */
	movapd	%xmm10, %xmm3			/* minc = DBL_MAX */

	/* ---- ii = i - 1 : c = sqrt(gamma*p / max(dens,tiny)) ---- */
	movsd	0(%rax), %xmm4			/* r = density */
	maxsd	%xmm0, %xmm4			/* r = (r > tiny) ? r : tiny */
	movsd	40(%rax), %xmm5			/* gamma */
	mulsd	32(%rax), %xmm5			/* gamma * p */
	divsd	%xmm4, %xmm5
	sqrtsd	%xmm5, %xmm5			/* c */
	minsd	32(%rax), %xmm2			/* minp = min(minp, p) */
	minsd	%xmm5, %xmm3			/* minc = min(minc, c) */

	/* ---- ii = i ---- */
	movsd	56(%rax), %xmm4
	maxsd	%xmm0, %xmm4
	movsd	96(%rax), %xmm5
	mulsd	88(%rax), %xmm5
	divsd	%xmm4, %xmm5
	sqrtsd	%xmm5, %xmm5
	minsd	88(%rax), %xmm2
	minsd	%xmm5, %xmm3

	/* ---- ii = i + 1 ---- */
	movsd	112(%rax), %xmm4
	maxsd	%xmm0, %xmm4
	movsd	152(%rax), %xmm5
	mulsd	144(%rax), %xmm5
	divsd	%xmm4, %xmm5
	sqrtsd	%xmm5, %xmm5
	minsd	144(%rax), %xmm2
	minsd	%xmm5, %xmm3

	/* divv = 0.5 * (vx[i+1] - vx[i-1]) */
	movsd	120(%rax), %xmm6
	subsd	8(%rax), %xmm6
	mulsd	%xmm11, %xmm6

	/* gradp = |0.5 * (p[i+1] - p[i-1])| */
	movsd	144(%rax), %xmm7
	subsd	32(%rax), %xmm7
	mulsd	%xmm11, %xmm7
	andpd	%xmm14, %xmm7

	/* cond1 = (gradp >= 0.5 * minp) */
	movapd	%xmm11, %xmm8
	mulsd	%xmm2, %xmm8			/* 0.5 * minp */
	ucomisd	%xmm8, %xmm7
	setae	%r8b

	/* cond2 = (-(0.1 * minc) >= divv) */
	movapd	%xmm12, %xmm9
	mulsd	%xmm3, %xmm9			/* 0.1 * minc */
	xorpd	%xmm15, %xmm9			/* -(0.1 * minc) */
	ucomisd	%xmm6, %xmm9
	setae	%r9b

	andb	%r9b, %r8b			/* cond1 && cond2 */
	movzbl	%r8b, %r8d
	movq	%r8, (%rdx,%rcx,8)		/* shock[i] = 0 or 1 */

	addq	$56, %rax			/* next cell */
	incq	%rcx
	cmpq	%rdi, %rcx
	jl	.Lloop
	ret
	.size	spark_shockdetect, .-spark_shockdetect

	.section .rodata
	.p2align	4
.Labsmask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.Lsignmask:
	.quad	0x8000000000000000
	.quad	0x8000000000000000
	.p2align	3
.Lhalf:
	.double	0.5
.Ltenth:
	.double	0.1
.Ldblmax:
	.quad	0x7fefffffffffffff		/* DBL_MAX */

	.section .note.GNU-stack,"",@progbits
