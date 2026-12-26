	.section .rodata
	.p2align 3
.LC_half:
	.double 0.5

	.text
	.p2align 4
	.globl spark_rkupdate
	.type spark_rkupdate, @function
spark_rkupdate:
	testq	%rdi, %rdi
	jle	.Ldone

	/* xmm0 = c3 * (dt / dx); c1, c2 and the floors stay in place. */
	divsd	%xmm1, %xmm0
	mulsd	%xmm4, %xmm0

.Lcell_loop:
	/* Save the two input densities for all conserved-value calculations. */
	movsd	0(%rsi), %xmm7		/* s0 density */
	movsd	0(%rdx), %xmm8		/* s density */

	/* Mass. */
	movapd	%xmm2, %xmm9
	mulsd	%xmm7, %xmm9		/* c1 * s0 density */
	movapd	%xmm3, %xmm10
	mulsd	%xmm8, %xmm10		/* c2 * s density */
	addsd	%xmm10, %xmm9
	movsd	40(%rcx), %xmm10
	subsd	0(%rcx), %xmm10
	mulsd	%xmm0, %xmm10
	subsd	%xmm10, %xmm9
	maxsd	%xmm5, %xmm9		/* new density, with its floor */
	movsd	%xmm9, 0(%rdx)

	/* X momentum and new x-velocity. */
	movsd	8(%rsi), %xmm10
	mulsd	%xmm7, %xmm10
	mulsd	%xmm2, %xmm10
	movsd	8(%rdx), %xmm11
	mulsd	%xmm8, %xmm11
	mulsd	%xmm3, %xmm11
	addsd	%xmm11, %xmm10
	movsd	48(%rcx), %xmm11
	subsd	8(%rcx), %xmm11
	mulsd	%xmm0, %xmm11
	subsd	%xmm11, %xmm10
	divsd	%xmm9, %xmm10
	movsd	%xmm10, 8(%rdx)

	/* Y momentum and new y-velocity. */
	movsd	16(%rsi), %xmm10
	mulsd	%xmm7, %xmm10
	mulsd	%xmm2, %xmm10
	movsd	16(%rdx), %xmm11
	mulsd	%xmm8, %xmm11
	mulsd	%xmm3, %xmm11
	addsd	%xmm11, %xmm10
	movsd	56(%rcx), %xmm11
	subsd	16(%rcx), %xmm11
	mulsd	%xmm0, %xmm11
	subsd	%xmm11, %xmm10
	divsd	%xmm9, %xmm10
	movsd	%xmm10, 16(%rdx)

	/* Z momentum and new z-velocity. */
	movsd	24(%rsi), %xmm10
	mulsd	%xmm7, %xmm10
	mulsd	%xmm2, %xmm10
	movsd	24(%rdx), %xmm11
	mulsd	%xmm8, %xmm11
	mulsd	%xmm3, %xmm11
	addsd	%xmm11, %xmm10
	movsd	64(%rcx), %xmm11
	subsd	24(%rcx), %xmm11
	mulsd	%xmm0, %xmm11
	subsd	%xmm11, %xmm10
	divsd	%xmm9, %xmm10
	movsd	%xmm10, 24(%rdx)

	/* Total energy and new total energy per unit mass. */
	movsd	32(%rsi), %xmm10
	mulsd	%xmm7, %xmm10
	mulsd	%xmm2, %xmm10
	movsd	32(%rdx), %xmm11
	mulsd	%xmm8, %xmm11
	mulsd	%xmm3, %xmm11
	addsd	%xmm11, %xmm10
	movsd	72(%rcx), %xmm11
	subsd	32(%rcx), %xmm11
	mulsd	%xmm0, %xmm11
	subsd	%xmm11, %xmm10
	divsd	%xmm9, %xmm10
	maxsd	%xmm6, %xmm10
	movsd	%xmm10, 32(%rdx)

	/* Internal energy = total energy - |velocity|^2 / 2. */
	movsd	8(%rdx), %xmm11
	mulsd	%xmm11, %xmm11
	movsd	16(%rdx), %xmm12
	mulsd	%xmm12, %xmm12
	addsd	%xmm12, %xmm11
	movsd	24(%rdx), %xmm12
	mulsd	%xmm12, %xmm12
	addsd	%xmm12, %xmm11
	mulsd	.LC_half(%rip), %xmm11
	subsd	%xmm11, %xmm10
	maxsd	%xmm6, %xmm10
	movsd	%xmm10, 40(%rdx)

	addq	$48, %rsi
	addq	$48, %rdx
	addq	$40, %rcx
	decq	%rdi
	jne	.Lcell_loop

.Ldone:
	ret
	.size spark_rkupdate, .-spark_rkupdate

	.section .note.GNU-stack,"",@progbits
