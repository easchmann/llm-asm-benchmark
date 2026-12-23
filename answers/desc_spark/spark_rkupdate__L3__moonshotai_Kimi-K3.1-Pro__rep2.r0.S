	.section .rodata
	.align 8
.LC_half:
	.double 0.5

	.text
	.globl spark_rkupdate
	.type spark_rkupdate, @function
spark_rkupdate:
	# Arguments:
	#   rdi = n, rsi = s0, rdx = s, rcx = flux
	#   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2
	#   xmm4 = c3, xmm5 = smalldens, xmm6 = smalle

	# xmm4 = c3 * dt / dx
	mulsd	%xmm0, %xmm4
	divsd	%xmm1, %xmm4

	.p2align 4
.Lcell_loop:
	# Conserved mass.  Preserve the old s density in xmm8 for the
	# momentum and energy calculations before overwriting s[0].
	movsd	0(%rsi), %xmm7
	mulsd	%xmm2, %xmm7
	movsd	0(%rdx), %xmm8
	movapd	%xmm8, %xmm9
	mulsd	%xmm3, %xmm9
	addsd	%xmm9, %xmm7

	movsd	40(%rcx), %xmm9
	subsd	0(%rcx), %xmm9
	mulsd	%xmm4, %xmm9
	subsd	%xmm9, %xmm7

	# New density, limited below by smalldens.
	maxsd	%xmm5, %xmm7
	movsd	%xmm7, 0(%rdx)

	# X momentum and new x velocity.
	movsd	0(%rsi), %xmm9
	mulsd	8(%rsi), %xmm9
	mulsd	%xmm2, %xmm9
	movapd	%xmm8, %xmm10
	mulsd	8(%rdx), %xmm10
	mulsd	%xmm3, %xmm10
	addsd	%xmm10, %xmm9

	movsd	48(%rcx), %xmm10
	subsd	8(%rcx), %xmm10
	mulsd	%xmm4, %xmm10
	subsd	%xmm10, %xmm9
	divsd	%xmm7, %xmm9
	movsd	%xmm9, 8(%rdx)

	# Y momentum and new y velocity.
	movsd	0(%rsi), %xmm9
	mulsd	16(%rsi), %xmm9
	mulsd	%xmm2, %xmm9
	movapd	%xmm8, %xmm10
	mulsd	16(%rdx), %xmm10
	mulsd	%xmm3, %xmm10
	addsd	%xmm10, %xmm9

	movsd	56(%rcx), %xmm10
	subsd	16(%rcx), %xmm10
	mulsd	%xmm4, %xmm10
	subsd	%xmm10, %xmm9
	divsd	%xmm7, %xmm9
	movsd	%xmm9, 16(%rdx)

	# Z momentum and new z velocity.
	movsd	0(%rsi), %xmm9
	mulsd	24(%rsi), %xmm9
	mulsd	%xmm2, %xmm9
	movapd	%xmm8, %xmm10
	mulsd	24(%rdx), %xmm10
	mulsd	%xmm3, %xmm10
	addsd	%xmm10, %xmm9

	movsd	64(%rcx), %xmm10
	subsd	24(%rcx), %xmm10
	mulsd	%xmm4, %xmm10
	subsd	%xmm10, %xmm9
	divsd	%xmm7, %xmm9
	movsd	%xmm9, 24(%rdx)

	# Conserved total energy and new total energy per unit mass.
	movsd	0(%rsi), %xmm9
	mulsd	32(%rsi), %xmm9
	mulsd	%xmm2, %xmm9
	movapd	%xmm8, %xmm10
	mulsd	32(%rdx), %xmm10
	mulsd	%xmm3, %xmm10
	addsd	%xmm10, %xmm9

	movsd	72(%rcx), %xmm10
	subsd	32(%rcx), %xmm10
	mulsd	%xmm4, %xmm10
	subsd	%xmm10, %xmm9
	divsd	%xmm7, %xmm9
	maxsd	%xmm6, %xmm9
	movsd	%xmm9, 32(%rdx)

	# Internal energy = total energy - |velocity|^2 / 2.
	movsd	8(%rdx), %xmm10
	mulsd	%xmm10, %xmm10
	movsd	16(%rdx), %xmm11
	mulsd	%xmm11, %xmm11
	addsd	%xmm11, %xmm10
	movsd	24(%rdx), %xmm11
	mulsd	%xmm11, %xmm11
	addsd	%xmm11, %xmm10
	mulsd	.LC_half(%rip), %xmm10

	subsd	%xmm10, %xmm9
	maxsd	%xmm6, %xmm9
	movsd	%xmm9, 40(%rdx)

	addq	$48, %rsi
	addq	$48, %rdx
	addq	$40, %rcx
	decq	%rdi
	jne	.Lcell_loop

	ret
	.size spark_rkupdate, .-spark_rkupdate

	.section .note.GNU-stack,"",@progbits
