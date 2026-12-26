/* void spark_flattening(long n, const double *q, double *flat)
 *
 * rdi = n, rsi = q, rdx = flat
 *
 * Cell c (c = -3 .. n+2) has 7 doubles at q[7*(c+3) .. 7*(c+3)+6]:
 *   +0 density, +8 u (x-velocity), +16 v, +24 w, +32 p, +40 gamma, +48 energy
 * Cell c density byte offset = 56*(c+3).
 *
 * With r9 pointing at the density of cell j:
 *   p[j-2] = [r9-80],  p[j-1] = [r9-24],  p[j] = [r9+32],
 *   p[j+1] = [r9+88],  p[j+2] = [r9+144],
 *   u[j-1] = [r9-48],  u[j+1] = [r9+64],  gamma[j] = [r9+40].
 *
 * Persistent registers:
 *   xmm8  = 1.0
 *   xmm9  = 0.85
 *   xmm10 = 0.85 - 0.75   (exact per Sterbenz; same as compile-time folding)
 *   xmm11 = 0.75
 *   xmm12 = 0.5           (== 0.75 - 0.25 exactly)
 *   xmm13 = absolute-value mask
 *   xmm14 = 1e-99
 *   xmm7  = m (accumulator for current i)
 */

	.text
	.globl	spark_flattening
	.type	spark_flattening, @function
spark_flattening:
	/* load loop-invariant constants */
	movsd	.Lone(%rip), %xmm8		/* 1.0 */
	movsd	.Lc085(%rip), %xmm9		/* 0.85 */
	movsd	.Lc075(%rip), %xmm11		/* 0.75 */
	movapd	%xmm9, %xmm10
	subsd	%xmm11, %xmm10			/* xmm10 = 0.85 - 0.75 */
	movsd	.Lhalf(%rip), %xmm12		/* 0.5 */
	movsd	.Ltiny(%rip), %xmm14		/* 1e-99 */
	movapd	.Labsmask(%rip), %xmm13		/* |x| mask */

	lea	112(%rsi), %r8			/* r8 -> density of cell i-1 */
	xor	%ecx, %ecx			/* i = 0 */

.Louter:
	movapd	%xmm8, %xmm7			/* m = 1.0 */
	mov	%r8, %r9			/* r9 -> cell j = i-1 */
	mov	$3, %r10d			/* j = i-1, i, i+1 */

.Linner:
	/* d1 = |p[j+1] - p[j-1]| */
	movsd	88(%r9), %xmm0			/* p[j+1] */
	subsd	-24(%r9), %xmm0			/* - p[j-1] */
	andpd	%xmm13, %xmm0			/* xmm0 = d1 (kept for z) */

	/* d2 = |p[j+2] - p[j-2]| */
	movsd	144(%r9), %xmm1			/* p[j+2] */
	subsd	-80(%r9), %xmm1			/* - p[j-2] */
	andpd	%xmm13, %xmm1			/* d2 */
	maxsd	%xmm14, %xmm1			/* max(d2, 1e-99) */

	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2			/* beta = d1 / max(d2,1e-99) */

	movapd	%xmm9, %xmm3
	subsd	%xmm2, %xmm3			/* 0.85 - beta */
	divsd	%xmm10, %xmm3			/* (0.85-beta)/(0.85-0.75) */

	movapd	%xmm8, %xmm4
	minsd	%xmm3, %xmm4			/* min(1, ...) */
	xorpd	%xmm5, %xmm5
	maxsd	%xmm4, %xmm5			/* f = max(0, min(1, ...)) */

	/* if (u[j+1] < u[j-1]) take the z branch;
	   else f = 1, so m = min(m, 1) leaves m unchanged: skip update. */
	movsd	64(%r9), %xmm6			/* u[j+1] */
	ucomisd	-48(%r9), %xmm6			/* compare u[j+1] with u[j-1] */
	jae	.Lnext_j			/* u[j+1] >= u[j-1]: f = 1 */

	/* z = d1 / (gamma[j] * p[j]) */
	movsd	40(%r9), %xmm1			/* gamma[j] */
	mulsd	32(%r9), %xmm1			/* gamma * p */
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2			/* z */

	movapd	%xmm11, %xmm3
	subsd	%xmm2, %xmm3			/* 0.75 - z */
	divsd	%xmm12, %xmm3			/* (0.75-z)/(0.75-0.25) */
	movapd	%xmm8, %xmm4
	minsd	%xmm3, %xmm4			/* min(1, ...) */
	maxsd	%xmm4, %xmm5			/* f = max(f, min(1, ...)) */

	minsd	%xmm5, %xmm7			/* m = min(m, f) */

.Lnext_j:
	add	$56, %r9			/* next j */
	dec	%r10d
	jnz	.Linner

	movsd	%xmm7, (%rdx,%rcx,8)		/* flat[i] = m */
	add	$56, %r8			/* next cell i-1 */
	inc	%rcx
	cmp	%rdi, %rcx
	jb	.Louter

	ret
	.size	spark_flattening, .-spark_flattening

	.section .rodata
	.align 8
.Lone:	.double	1.0
.Lc085:	.double	0.85
.Lc075:	.double	0.75
.Lhalf:	.double	0.5
.Ltiny:	.double	1e-99
	.align 16
.Labsmask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff

	.section .note.GNU-stack,"",@progbits
