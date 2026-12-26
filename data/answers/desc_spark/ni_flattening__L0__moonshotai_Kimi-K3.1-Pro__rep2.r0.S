	.text
	.globl ni_flattening
	.type ni_flattening, @function
ni_flattening:
	testq	%rdi, %rdi
	jle	.Ldone

	movsd	.LCtiny(%rip), %xmm8
	movsd	.LC085(%rip), %xmm9
	movsd	.LC010(%rip), %xmm10
	movsd	.LC075(%rip), %xmm11
	movsd	.LC050(%rip), %xmm12
	movsd	.LCone(%rip), %xmm13
	xorpd	%xmm14, %xmm14
	movdqa	.LCabsmask(%rip), %xmm15

	/* rcx points to Q(i, DENS), initially cell 0. */
	leaq	112(%rsi), %rcx

	.p2align 4
.Lloop:
	/* dp = fabs(Q(i+1,PRES) - Q(i-1,PRES)). */
	movsd	88(%rcx), %xmm0
	subsd	-24(%rcx), %xmm0
	andpd	%xmm15, %xmm0

	/* dp2 = fabs(Q(i+2,PRES) - Q(i-2,PRES)). */
	movsd	144(%rcx), %xmm1
	subsd	-80(%rcx), %xmm1
	andpd	%xmm15, %xmm1

	/* Denominator for b. */
	maxsd	%xmm8, %xmm1
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2		/* b */

	/* z = dp / (Q(i,GAMC) * Q(i,PRES)). */
	movsd	40(%rcx), %xmm3
	mulsd	32(%rcx), %xmm3
	movapd	%xmm0, %xmm4
	divsd	%xmm3, %xmm4		/* z */

	/* a = clamp((0.85 - b) / 0.10, 0.0, 1.0). */
	movapd	%xmm9, %xmm0
	subsd	%xmm2, %xmm0
	divsd	%xmm10, %xmm0
	minsd	%xmm13, %xmm0
	maxsd	%xmm14, %xmm0

	movapd	%xmm13, %xmm5		/* f = 1.0 */

	/* Enter the velocity-dependent part only for an ordered
	   Q(i+1,VELX) < Q(i,VELX) comparison. */
	movsd	8(%rcx), %xmm2
	ucomisd	64(%rcx), %xmm2
	jbe	.Lstore

	/* fz = min((0.75 - z) / 0.50, 1.0). */
	movapd	%xmm11, %xmm2
	subsd	%xmm4, %xmm2
	divsd	%xmm12, %xmm2
	minsd	%xmm13, %xmm2

	/* f = a > fz ? a : fz. */
	movapd	%xmm0, %xmm5
	maxsd	%xmm2, %xmm5

.Lstore:
	/* flat[i] = f < 1.0 ? f : 1.0. */
	minsd	%xmm13, %xmm5
	movsd	%xmm5, (%rdx)

	addq	$56, %rcx
	addq	$8, %rdx
	decq	%rdi
	jne	.Lloop

.Ldone:
	ret
	.size	ni_flattening, .-ni_flattening

	.section .rodata
	.p2align 4
.LCabsmask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.LCtiny:
	.double	1e-99
.LC085:
	.double	0.85
.LC010:
	.double	0.10
.LC075:
	.double	0.75
.LC050:
	.double	0.50
.LCone:
	.double	1.0

	.section .note.GNU-stack,"",@progbits
