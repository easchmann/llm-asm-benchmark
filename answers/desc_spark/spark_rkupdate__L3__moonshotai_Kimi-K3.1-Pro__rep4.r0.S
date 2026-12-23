	.section .rodata
	.p2align 3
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

	# xmm0 = c3 * dt / dx
	mulsd	%xmm4, %xmm0
	divsd	%xmm1, %xmm0
	movsd	.LC_half(%rip), %xmm7

	.p2align 4
.Lcell_loop:
	# Combined mass, initially in xmm8.
	movsd	0(%rsi), %xmm8
	mulsd	%xmm2, %xmm8
	movsd	0(%rdx), %xmm13
	mulsd	%xmm3, %xmm13
	addsd	%xmm13, %xmm8
	movsd	40(%rcx), %xmm13
	subsd	0(%rcx), %xmm13
	mulsd	%xmm0, %xmm13
	subsd	%xmm13, %xmm8

	# New density, with its lower bound.  Keep it in xmm8.
	maxsd	%xmm5, %xmm8

	# Combined x-momentum and new x-velocity.
	movsd	0(%rsi), %xmm13
	mulsd	8(%rsi), %xmm13
	mulsd	%xmm2, %xmm13
	movsd	0(%rdx), %xmm14
	mulsd	8(%rdx), %xmm14
	mulsd	%xmm3, %xmm14
	addsd	%xmm14, %xmm13
	movsd	48(%rcx), %xmm14
	subsd	8(%rcx), %xmm14
	mulsd	%xmm0, %xmm14
	subsd	%xmm14, %xmm13
	divsd	%xmm8, %xmm13
	movapd	%xmm13, %xmm9

	# Combined y-momentum and new y-velocity.
	movsd	0(%rsi), %xmm13
	mulsd	16(%rsi), %xmm13
	mulsd	%xmm2, %xmm13
	movsd	0(%rdx), %xmm14
	mulsd	16(%rdx), %xmm14
	mulsd	%xmm3, %xmm14
	addsd	%xmm14, %xmm13
	movsd	56(%rcx), %xmm14
	subsd	16(%rcx), %xmm14
	mulsd	%xmm0, %xmm14
	subsd	%xmm14, %xmm13
	divsd	%xmm8, %xmm13
	movapd	%xmm13, %xmm10

	# Combined z-momentum and new z-velocity.
	movsd	0(%rsi), %xmm13
	mulsd	24(%rsi), %xmm13
	mulsd	%xmm2, %xmm13
	movsd	0(%rdx), %xmm14
	mulsd	24(%rdx), %xmm14
	mulsd	%xmm3, %xmm14
	addsd	%xmm14, %xmm13
	movsd	64(%rcx), %xmm14
	subsd	24(%rcx), %xmm14
	mulsd	%xmm0, %xmm14
	subsd	%xmm14, %xmm13
	divsd	%xmm8, %xmm13
	movapd	%xmm13, %xmm11

	# Combined conserved energy and new total energy per unit mass.
	movsd	0(%rsi), %xmm12
	mulsd	32(%rsi), %xmm12
	mulsd	%xmm2, %xmm12
	movsd	0(%rdx), %xmm13
	mulsd	32(%rdx), %xmm13
	mulsd	%xmm3, %xmm13
	addsd	%xmm13, %xmm12
	movsd	72(%rcx), %xmm13
	subsd	32(%rcx), %xmm13
	mulsd	%xmm0, %xmm13
	subsd	%xmm13, %xmm12
	divsd	%xmm8, %xmm12
	maxsd	%xmm6, %xmm12

	# xmm13 = 0.5 * (u*u + v*v + w*w).
	movapd	%xmm9, %xmm13
	mulsd	%xmm13, %xmm13
	movapd	%xmm10, %xmm14
	mulsd	%xmm14, %xmm14
	addsd	%xmm14, %xmm13
	movapd	%xmm11, %xmm14
	mulsd	%xmm14, %xmm14
	addsd	%xmm14, %xmm13
	mulsd	%xmm7, %xmm13

	# New internal energy per unit mass, with its lower bound.
	movapd	%xmm12, %xmm14
	subsd	%xmm13, %xmm14
	maxsd	%xmm6, %xmm14

	# Delaying all stores until here preserves the old s density and state
	# values needed by every component above.
	movsd	%xmm8,  0(%rdx)
	movsd	%xmm9,  8(%rdx)
	movsd	%xmm10, 16(%rdx)
	movsd	%xmm11, 24(%rdx)
	movsd	%xmm12, 32(%rdx)
	movsd	%xmm14, 40(%rdx)

	addq	$48, %rsi
	addq	$48, %rdx
	addq	$40, %rcx
	decq	%rdi
	jnz	.Lcell_loop

	ret
	.size spark_rkupdate, .-spark_rkupdate

	.section .note.GNU-stack,"",@progbits
