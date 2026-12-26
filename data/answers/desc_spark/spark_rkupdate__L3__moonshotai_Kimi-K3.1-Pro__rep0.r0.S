	.text
	.globl	spark_rkupdate
	.type	spark_rkupdate, @function

# Arguments:
#   rdi   = n
#   rsi   = s0
#   rdx   = s
#   rcx   = flux
#   xmm0  = dt
#   xmm1  = dx
#   xmm2  = c1
#   xmm3  = c2
#   xmm4  = c3
#   xmm5  = smalldens
#   xmm6  = smalle

spark_rkupdate:
	# xmm0 = c3 * (dt / dx)
	divsd	%xmm1, %xmm0
	mulsd	%xmm4, %xmm0
	movsd	.LC_half(%rip), %xmm7

	.p2align 4
.Lcell_loop:
	# Keep both input densities available while constructing all five
	# conserved quantities.
	movsd	0(%rsi), %xmm12		# s0 density
	movsd	0(%rdx), %xmm13		# s density

	# Combined mass, followed by the density lower bound.
	movapd	%xmm12, %xmm8
	mulsd	%xmm2, %xmm8
	movapd	%xmm13, %xmm1
	mulsd	%xmm3, %xmm1
	addsd	%xmm1, %xmm8

	movsd	40(%rcx), %xmm1		# right mass flux
	subsd	0(%rcx), %xmm1		# minus left mass flux
	mulsd	%xmm0, %xmm1
	subsd	%xmm1, %xmm8
	maxsd	%xmm5, %xmm8		# xmm8 = new density

	# New x-velocity: combined x-momentum divided by new density.
	movsd	8(%rsi), %xmm9
	mulsd	%xmm12, %xmm9
	mulsd	%xmm2, %xmm9
	movsd	8(%rdx), %xmm1
	mulsd	%xmm13, %xmm1
	mulsd	%xmm3, %xmm1
	addsd	%xmm1, %xmm9
	movsd	48(%rcx), %xmm1
	subsd	8(%rcx), %xmm1
	mulsd	%xmm0, %xmm1
	subsd	%xmm1, %xmm9
	divsd	%xmm8, %xmm9

	# New y-velocity.
	movsd	16(%rsi), %xmm10
	mulsd	%xmm12, %xmm10
	mulsd	%xmm2, %xmm10
	movsd	16(%rdx), %xmm1
	mulsd	%xmm13, %xmm1
	mulsd	%xmm3, %xmm1
	addsd	%xmm1, %xmm10
	movsd	56(%rcx), %xmm1
	subsd	16(%rcx), %xmm1
	mulsd	%xmm0, %xmm1
	subsd	%xmm1, %xmm10
	divsd	%xmm8, %xmm10

	# New z-velocity.
	movsd	24(%rsi), %xmm11
	mulsd	%xmm12, %xmm11
	mulsd	%xmm2, %xmm11
	movsd	24(%rdx), %xmm1
	mulsd	%xmm13, %xmm1
	mulsd	%xmm3, %xmm1
	addsd	%xmm1, %xmm11
	movsd	64(%rcx), %xmm1
	subsd	24(%rcx), %xmm1
	mulsd	%xmm0, %xmm1
	subsd	%xmm1, %xmm11
	divsd	%xmm8, %xmm11

	# Combined conserved energy, converted to total energy per unit mass.
	movsd	32(%rsi), %xmm14
	mulsd	%xmm12, %xmm14
	mulsd	%xmm2, %xmm14
	movsd	32(%rdx), %xmm1
	mulsd	%xmm13, %xmm1
	mulsd	%xmm3, %xmm1
	addsd	%xmm1, %xmm14
	movsd	72(%rcx), %xmm1
	subsd	32(%rcx), %xmm1
	mulsd	%xmm0, %xmm1
	subsd	%xmm1, %xmm14
	divsd	%xmm8, %xmm14
	maxsd	%xmm6, %xmm14

	# Internal energy = total energy - 0.5*(u*u + v*v + w*w),
	# with its lower bound applied afterwards.
	movapd	%xmm9, %xmm1
	mulsd	%xmm9, %xmm1
	movapd	%xmm10, %xmm4
	mulsd	%xmm10, %xmm4
	addsd	%xmm4, %xmm1
	movapd	%xmm11, %xmm4
	mulsd	%xmm11, %xmm4
	addsd	%xmm4, %xmm1
	mulsd	%xmm7, %xmm1

	movapd	%xmm14, %xmm4
	subsd	%xmm1, %xmm4
	maxsd	%xmm6, %xmm4

	# Store all six values.  The old s values have all been consumed.
	movsd	%xmm8, 0(%rdx)
	movsd	%xmm9, 8(%rdx)
	movsd	%xmm10, 16(%rdx)
	movsd	%xmm11, 24(%rdx)
	movsd	%xmm14, 32(%rdx)
	movsd	%xmm4, 40(%rdx)

	addq	$48, %rsi
	addq	$48, %rdx
	addq	$40, %rcx
	decq	%rdi
	jne	.Lcell_loop

	ret
	.size	spark_rkupdate, .-spark_rkupdate

	.section	.rodata
	.align 8
.LC_half:
	.double	0.5

	.section	.note.GNU-stack,"",@progbits
