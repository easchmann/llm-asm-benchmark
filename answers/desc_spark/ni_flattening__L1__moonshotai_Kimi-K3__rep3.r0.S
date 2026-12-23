/* ni_flattening(long n, const double *q, double *flat)
 *
 * System V AMD64: rdi = n, rsi = q, rdx = flat.
 *
 * Value v of cell i is q[7*(i+2)+v]; v: 0=density, 1=u, 2,3=other vel,
 * 4=pressure, 5=gamma, 6=internal energy.
 * With r8 = 56*i (bytes), the needed fields are at offsets from (rsi+r8):
 *   p[i-2] = +32   p[i-1] = +88    u[i]   = +120
 *   p[i ]  = +144  gamma[i] = +152 u[i+1] = +176
 *   p[i+1] = +200  p[i+2]  = +256
 */

	.text
	.globl	ni_flattening
	.type	ni_flattening, @function
ni_flattening:
	movdqa	.Labsmask(%rip), %xmm8	/* |x| mask */
	movsd	.Ltiny(%rip), %xmm9	/* 1e-99 */
	movsd	.Lone(%rip), %xmm10	/* 1.0 */
	movsd	.Lc085(%rip), %xmm11	/* 0.85 */
	movsd	.Lc010(%rip), %xmm12	/* 0.10 */
	movsd	.Lc075(%rip), %xmm13	/* 0.75 */
	movsd	.Lc050(%rip), %xmm14	/* 0.50 */
	pxor	%xmm15, %xmm15		/* 0.0 */
	xorl	%ecx, %ecx		/* i = 0 */
	xorl	%r8d, %r8d		/* byte offset 56*i = 0 */

.Lloop:
	/* d1 = |p[i+1] - p[i-1]| */
	movsd	200(%rsi,%r8), %xmm0
	subsd	88(%rsi,%r8), %xmm0
	andpd	%xmm8, %xmm0

	/* d2 = |p[i+2] - p[i-2]| */
	movsd	256(%rsi,%r8), %xmm1
	subsd	32(%rsi,%r8), %xmm1
	andpd	%xmm8, %xmm1

	/* b = d1 / max(d2, 1e-99) */
	movsd	%xmm9, %xmm2
	maxsd	%xmm1, %xmm2		/* xmm2 = max(d2, 1e-99) */
	movsd	%xmm0, %xmm3
	divsd	%xmm2, %xmm3		/* xmm3 = b */

	/* z = d1 / (gamma[i] * p[i]) */
	movsd	152(%rsi,%r8), %xmm4
	mulsd	144(%rsi,%r8), %xmm4	/* gamma[i]*p[i] */
	movsd	%xmm0, %xmm5
	divsd	%xmm4, %xmm5		/* xmm5 = z */

	/* a = max(0, min(1, (0.85 - b) / 0.10)) */
	movsd	%xmm11, %xmm2
	subsd	%xmm3, %xmm2		/* 0.85 - b */
	divsd	%xmm12, %xmm2		/* / 0.10 */
	minsd	%xmm10, %xmm2		/* min(t, 1) */
	maxsd	%xmm15, %xmm2		/* xmm2 = a = max(t, 0) */

	/* if (u[i+1] < u[i])
	       f = max(a, min(1, (0.75 - z) / 0.50));
	   else
	       f = 1;                                  */
	movsd	176(%rsi,%r8), %xmm1	/* u[i+1] */
	ucomisd	120(%rsi,%r8), %xmm1	/* compare u[i+1] against u[i] */
	jp	.Lunit			/* unordered: treat as false */
	jae	.Lunit			/* u[i+1] >= u[i]: f = 1 */

	movsd	%xmm13, %xmm4
	subsd	%xmm5, %xmm4		/* 0.75 - z */
	divsd	%xmm14, %xmm4		/* / 0.50 */
	minsd	%xmm10, %xmm4		/* min(s, 1) */
	maxsd	%xmm4, %xmm2		/* f = max(a, min(1, s)) */
	movsd	%xmm2, %xmm3
	jmp	.Lstore

.Lunit:
	movsd	%xmm10, %xmm3		/* f = 1.0 */

.Lstore:
	/* flat[i] = min(1, f) */
	minsd	%xmm10, %xmm3
	movsd	%xmm3, (%rdx,%rcx,8)

	addq	$1, %rcx
	addq	$56, %r8
	cmpq	%rdi, %rcx
	jl	.Lloop
	ret
	.size	ni_flattening, .-ni_flattening

	.section	.rodata
	.p2align	4
.Labsmask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.Ltiny:
	.double	1e-99
.Lone:
	.double	1.0
.Lc085:
	.double	0.85
.Lc010:
	.double	0.10
.Lc075:
	.double	0.75
.Lc050:
	.double	0.50

	.section	.note.GNU-stack,"",@progbits
