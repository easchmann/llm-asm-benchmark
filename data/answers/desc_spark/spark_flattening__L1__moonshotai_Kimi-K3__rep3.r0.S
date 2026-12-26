	.text
	.p2align 4

	.macro UPDATE_CELL
	# d1 = |p[j+1] - p[j-1]|
	movsd	88(%rsi,%r8), %xmm0
	subsd	-24(%rsi,%r8), %xmm0
	andpd	.Labs_mask(%rip), %xmm0

	# d2 = |p[j+2] - p[j-2]|
	movsd	144(%rsi,%r8), %xmm1
	subsd	-80(%rsi,%r8), %xmm1
	andpd	.Labs_mask(%rip), %xmm1

	# beta = d1 / max(d2, 1e-99)
	maxsd	%xmm10, %xmm1
	movaps	%xmm0, %xmm2
	divsd	%xmm1, %xmm2

	# z = d1 / (gamma[j] * p[j])
	movsd	40(%rsi,%r8), %xmm3
	mulsd	32(%rsi,%r8), %xmm3
	movaps	%xmm0, %xmm4
	divsd	%xmm3, %xmm4

	# f = max(0, min(1, (0.85 - beta) / 0.1))
	movaps	%xmm11, %xmm5
	subsd	%xmm2, %xmm5
	divsd	%xmm12, %xmm5
	minsd	%xmm8, %xmm5
	maxsd	%xmm9, %xmm5

	# Compare u[j+1] with u[j-1].
	movsd	64(%rsi,%r8), %xmm6
	ucomisd	-48(%rsi,%r8), %xmm6
	jp	1f			# Unordered: use the else branch.
	jb	2f			# u[j+1] < u[j-1]

1:	# Else: f = 1.
	movaps	%xmm8, %xmm5
	jmp	3f

2:	# f = max(f, min(1, (0.75 - z) / 0.5)).
	movaps	%xmm13, %xmm7
	subsd	%xmm4, %xmm7
	divsd	%xmm14, %xmm7
	minsd	%xmm8, %xmm7
	maxsd	%xmm7, %xmm5

3:	# m = min(m, f)
	minsd	%xmm5, %xmm15
	.endm

	.globl	spark_flattening
	.type	spark_flattening, @function
spark_flattening:
	testq	%rdi, %rdi
	jle	.Ldone

	xorpd	%xmm9, %xmm9
	movsd	.Lone(%rip), %xmm8
	movsd	.Ltiny(%rip), %xmm10
	movsd	.Lc085(%rip), %xmm11
	movsd	.Lc01(%rip), %xmm12
	movsd	.Lc075(%rip), %xmm13
	movsd	.Lc05(%rip), %xmm14

	# Begin at cell -1: address q + 56 * ((-1) + 3).
	movl	$112, %r8d

.Lcell_loop:
	movaps	%xmm8, %xmm15		# m = 1

	# j = i-1, i, i+1
	UPDATE_CELL
	addq	$56, %r8
	UPDATE_CELL
	addq	$56, %r8
	UPDATE_CELL

	# Net advance from the starting cell for this i to the one for i+1.
	subq	$56, %r8

	movsd	%xmm15, (%rdx)
	addq	$8, %rdx
	decq	%rdi
	jne	.Lcell_loop

.Ldone:
	ret
	.size	spark_flattening, .-spark_flattening

	.section .rodata
	.p2align 4
.Labs_mask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.Lone:
	.double	1.0
.Ltiny:
	.double	1.0e-99
.Lc085:
	.double	0.85
.Lc01:
	.double	0.1
.Lc075:
	.double	0.75
.Lc05:
	.double	0.5

	.section .note.GNU-stack,"",@progbits
