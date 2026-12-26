	.text
	.globl	spark_flattening
	.type	spark_flattening, @function

/*
 * void spark_flattening(long n, const double *q, double *flat)
 *   rdi = n
 *   rsi = q
 *   rdx = flat
 *
 * Layout: q has (n+6) cells, each 7 doubles:
 *   offset = 7*(cell_index+3) + component
 *   components: 0=density, 1=x-velocity, 2=y-velocity, 3=z-velocity,
 *               4=pressure, 5=gamma, 6=internal_energy
 */
spark_flattening:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$8, %rsp

	mov	%rdi, %r15		/* n */
	mov	%rsi, %r12		/* q */
	mov	%rdx, %r13		/* flat */

	test	%r15, %r15
	jle	.Ldone			/* n<=0, nothing to do */

	/* Preload constants for vector use */
	mov	$1, %rbx
	cvtsi2sd	%rbx, %xmm15	/* 1.0 */
	mov	$4, %eax
	cvtsi2sd	%rax, %xmm14	/* 4.0 not used, but we keep similar pattern */
	
	/* We use scalar because branches inside the loop make vectorization awkward.
	   We'll load two d2 values using scalar loads, compute max(d2,1e-99) etc.
	*/

	/* Loop over cells i = 0 .. n-1 */
	xor	%r14, %r14		/* i */
.Lloop_i:
	cmp	%r15, %r14
	jge	.Ldone

	/* Initialize m = 1.0 */
	movsd	.Lone(%rip), %xmm13	/* m = 1.0 */

	/* We need to process j = i-1, i, i+1 */
	/* For j = i-1 */
	leaq	-1(%r14), %rax		/* j = i-1 */
	call	.compute_f
	movsd	%xmm0, %xmm12		/* f for j=i-1 */
	minsd	%xmm12, %xmm13		/* m = min(m, f) */

	/* For j = i */
	mov	%r14, %rax
	call	.compute_f
	movsd	%xmm0, %xmm12
	minsd	%xmm12, %xmm13

	/* For j = i+1 */
	leaq	1(%r14), %rax
	call	.compute_f
	movsd	%xmm0, %xmm12
	minsd	%xmm12, %xmm13

	/* flat[i] = m */
	movsd	%xmm13, (%r13,%r14,8)
	inc	%r14
	jmp	.Lloop_i

.Ldone:
	add	$8, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

/* ------------------------------------------------------------------
 * .compute_f:
 *   Input:  rax = j  (the center index)
 *   Uses:   r12 = q, rdi = leftover (used as scratch), xmm13 = m (unchanged)
 *   Output: xmm0 = f  (double)
 *   Also clobbers xmm0-xmm11, rax, rcx, rdx, rsi, rdi (but not r14/r15/r12/r13)
 */
.compute_f:
	/* Compute indices for j-2, j-1, j, j+1, j+2 */
	/* We need p[j+1] - p[j-1] and p[j+2] - p[j-2] */
	/* p inside q is at offset 7*(cell+3)+4 */
	mov	%rax, %rcx			/* j */
	sub	$1, %rcx			/* j-1 */
	imul	$7, %rcx, %rcx
	add	$21, %rcx			/* 7*( (j-1)+3 ) = 7*(j+2) */
	/* offset in doubles = 7*(j+2) + 4 */
	leaq	(%r12,%rcx,8), %rdx
	movsd	4*8(%rdx), %xmm0		/* p[j-1] */

	leaq	(%r12,%rax,8), %rdx		/* j+3? we do later carefully */

	/* We'll recompute step by step for clarity */
	/* p[j+1] */
	mov	%rax, %rcx
	add	$1, %rcx
	imul	$7, %rcx, %rcx
	add	$21, %rcx			/* 7*(j+4) = 7*(j+4) -> but easier: 7*( (j+1)+3 ) */
	leaq	(%r12,%rcx,8), %rdx
	movsd	4*8(%rdx), %xmm1		/* p[j+1] */

	subsd	%xmm0, %xmm1			/* p[j+1] - p[j-1] */
	andpd	.Labsmask(%rip), %xmm1		/* |...| */
	movsd	%xmm1, %xmm11			/* d1 */

	/* p[j-2] */
	mov	%rax, %rcx
	sub	$2, %rcx
	imul	$7, %rcx, %rcx
	add	$21, %rcx
	leaq	(%r12,%rcx,8), %rdx
	movsd	4*8(%rdx), %xmm2		/* p[j-2] */

	/* p[j+2] */
	mov	%rax, %rcx
	add	$2, %rcx
	imul	$7, %rcx, %rcx
	add	$21, %rcx
	leaq	(%r12,%rcx,8), %rdx
	movsd	4*8(%rdx), %xmm3		/* p[j+2] */

	subsd	%xmm2, %xmm3			/* p[j+2] - p[j-2] */
	andpd	.Labsmask(%rip), %xmm3		/* |...| -> d2 */

	/* max(d2, 1e-99) */
	movsd	.Lsmall(%rip), %xmm4
	maxsd	%xmm4, %xmm3			/* max(d2, small) */

	/* beta = d1 / max(d2,small) */
	divsd	%xmm3, %xmm11			/* beta */

	/* gamma[j] */
	mov	%rax, %rcx
	imul	$7, %rcx, %rcx
	add	$21, %rcx
	leaq	(%r12,%rcx,8), %rdx
	movsd	5*8(%rdx), %xmm5		/* gamma[j] */

	/* p[j] */
	movsd	4*8(%rdx), %xmm6		/* p[j] */

	/* z = d1 / (gamma[j] * p[j]) */
	mulsd	%xmm6, %xmm5			/* gamma*p */
	divsd	%xmm5, %xmm11			/* z_original from d1? Wait: we used xmm11 as d1 for beta, we lost it. Need to recompute d1. */
	/* Weâll redo: keep d1 in xmm0 before dividing. Let's restructure to avoid clobber. */

	/* ------------------------------------------------------------------ */
	/* We used xmm11 as beta. But we still need d1 for z. So we'll redo. */
	/* Actually easier: recompute d1 now. */
	/* ------------------------------------------------------------------ */
	/* p[j+1] - p[j-1] */
	mov	%rax, %rcx
	add	$1, %rcx
	imul	$7, %rcx, %rcx
	add	$21, %rcx
	leaq	(%r12,%rcx,8), %rdx
	movsd	4*8(%rdx), %xmm7		/* p[j+1] */

	mov	%rax, %rcx
	sub	$1, %rcx
	imul	$7, %rcx, %rcx
	add	$21, %rcx
	leaq	(%r12,%rcx,8), %rdx
	movsd	4*8(%rdx), %xmm8		/* p[j-1] */
	subsd	%xmm8, %xmm7
	andpd	.Labsmask(%rip), %xmm7		/* d1 */

	/* Now we have d1 in xmm7, beta in xmm11 (already computed). */
	/* z = d1 / (gamma[j]*p[j]) */
	mulsd	%xmm6, %xmm5			/* gamma*p (already in xmm5) – note we had multiplied earlier, but we have xmm5 = gamma*p now. */
	divsd	%xmm5, %xmm7			/* z = d1 / (gamma*p) */

	/* Now f1 = (0.85 - beta) / (0.85 - 0.75) */
	movsd	.Lc085(%rip), %xmm9		/* 0.85 */
	subsd	%xmm11, %xmm9			/* 0.85 - beta */
	movsd	.Lc010(%rip), %xmm10		/* 0.10 */
	divsd	%xmm10, %xmm9			/* (0.85 - beta)/0.10 */

	/* clamp f1 to [0,1] */
	xorpd	%xmm4, %xmm4
	maxsd	%xmm4, %xmm9
	movsd	.Lone(%rip), %xmm4
	minsd	%xmm4, %xmm9			/* f1 = min(1, max(0, ...)) */

	/* Now check u[j+1] < u[j-1] */
	/* u is component 1 of q */
	mov	%rax, %rcx
	add	$1, %rcx
	imul	$7, %rcx, %rcx
	add	$21, %rcx
	leaq	(%r12,%rcx,8), %rdx
	movsd	1*8(%rdx), %xmm0		/* u[j+1] */

	mov	%rax, %rcx
	sub	$1, %rcx
	imul	$7, %rcx, %rcx
	add	$21, %rcx
	leaq	(%r12,%rcx,8), %rdx
	movsd	1*8(%rdx), %xmm1		/* u[j-1] */

	ucomisd	%xmm1, %xmm0
	jae	.Lelse

	/* u[j+1] < u[j-1] => f = max(f1, min(1, (0.75 - z)/(0.75-0.25))) */
	movsd	.Lc075(%rip), %xmm2		/* 0.75 */
	subsd	%xmm7, %xmm2			/* 0.75 - z */
	movsd	.Lc050(%rip), %xmm3		/* 0.50 */
	divsd	%xmm3, %xmm2			/* (0.75 - z)/0.50 */
	xorpd	%xmm4, %xmm4
	maxsd	%xmm4, %xmm2
	movsd	.Lone(%rip), %xmm4
	minsd	%xmm4, %xmm2			/* min(1, ...) */
	maxsd	%xmm2, %xmm9			/* f = max(f1, that) */
	jmp	.Lstore_f

.Lelse:
	/* else f = 1.0 */
	movsd	.Lone(%rip), %xmm9

.Lstore_f:
	movsd	%xmm9, %xmm0			/* return value */
	ret

	.section .rodata
.Labsmask:
	.quad	0x7fffffffffffffff
	.quad	0
.Lone:
	.double	1.0
.Lsmall:
	.double	1e-99
.Lc085:
	.double	0.85
.Lc010:
	.double	0.10
.Lc075:
	.double	0.75
.Lc050:
	.double	0.50
	.text
	.size	spark_flattening, .-spark_flattening
