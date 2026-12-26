/* void ni_flattening(long n, const double *q, double *flat)
 * rdi = n, rsi = q, rdx = flat
 *
 * Cell c (c = -2 .. n+1) starts at byte offset 56*(c+2) from q.
 * r8 points at the centre cell i (q + 112 + 56*i).
 * Field offsets within a cell: DENS=0, VELX=8, VELY=16, VELZ=24,
 *                              PRES=32, GAMC=40, RHOE=48.
 */

	.text
	.globl	ni_flattening
	.type	ni_flattening, @function

ni_flattening:
	testq	%rdi, %rdi
	jle	.Ldone

	leaq	112(%rsi), %r8		/* r8 -> centre cell of i = 0 */
	xorl	%ecx, %ecx		/* rcx = i */

.Lloop:
	/* dp = |P(i+1) - P(i-1)| */
	movsd	88(%r8), %xmm0		/* PRES(i+1) */
	subsd	-24(%r8), %xmm0		/* - PRES(i-1) */
	andpd	.Labsmask(%rip), %xmm0

	/* dp2 = |P(i+2) - P(i-2)| */
	movsd	144(%r8), %xmm1		/* PRES(i+2) */
	subsd	-80(%r8), %xmm1		/* - PRES(i-2) */
	andpd	.Labsmask(%rip), %xmm1

	/* denom = dp2 > 1e-99 ? dp2 : 1e-99 */
	maxsd	.Lmin99(%rip), %xmm1

	/* b = dp / denom */
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2		/* xmm2 = b */

	/* z = dp / (GAMC(i) * PRES(i)) */
	movsd	40(%r8), %xmm3
	mulsd	32(%r8), %xmm3
	divsd	%xmm3, %xmm0		/* xmm0 = z */

	/* a = (0.85 - b) / 0.10, clamped to [0, 1] */
	movsd	.L085(%rip), %xmm4
	subsd	%xmm2, %xmm4		/* 0.85 - b */
	divsd	.L010(%rip), %xmm4
	minsd	.L1(%rip), %xmm4	/* a < 1.0 ? a : 1.0 */
	maxsd	.L0(%rip), %xmm4	/* a > 0.0 ? a : 0.0  (xmm4 = a) */

	/* f = 1.0 */
	movsd	.L1(%rip), %xmm5

	/* if (VELX(i+1) < VELX(i)) */
	movsd	8(%r8), %xmm6		/* VELX(i) */
	ucomisd	64(%r8), %xmm6		/* compare VELX(i) with VELX(i+1) */
	jbe	.Lstore			/* not (VELX(i) > VELX(i+1)), or unordered */

	/* fz = min((0.75 - z) / 0.50, 1.0) */
	movsd	.L075(%rip), %xmm7
	subsd	%xmm0, %xmm7		/* 0.75 - z */
	divsd	.L050(%rip), %xmm7
	minsd	.L1(%rip), %xmm7	/* fz < 1.0 ? fz : 1.0 */

	/* f = a > fz ? a : fz */
	movapd	%xmm4, %xmm5
	maxsd	%xmm7, %xmm5

.Lstore:
	/* flat[i] = f < 1.0 ? f : 1.0 */
	minsd	.L1(%rip), %xmm5
	movsd	%xmm5, (%rdx,%rcx,8)

	addq	$56, %r8
	incq	%rcx
	cmpq	%rdi, %rcx
	jl	.Lloop

.Ldone:
	ret

	.size	ni_flattening, .-ni_flattening

	.section	.rodata
	.p2align 4
.Labsmask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.p2align 3
.Lmin99:
	.double	1e-99
.L085:
	.double	0.85
.L010:
	.double	0.10
.L075:
	.double	0.75
.L050:
	.double	0.50
.L1:
	.double	1.0
.L0:
	.double	0.0

	.section	.note.GNU-stack,"",@progbits
