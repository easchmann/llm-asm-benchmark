	.section .rodata
	.align 32
_mask0:
	.quad 0, -1, -1, -1
	.align 32
_mask2:
	.quad 0, 0, -1, -1

	.text
	.globl prefix_sum
	.type prefix_sum, @function
prefix_sum:
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rsi, %r12		# r12 = a
	movq	%rdx, %r13		# r13 = out
	movq	%rdi, %r14		# r14 = n
	xorq	%r15, %r15		# r15 = s (running sum)

	.align 4
.Lmain_loop:
	cmpq	$4, %r14
	jb		.Ltail

	vmovdqu	(%r12), %ymm0		# load 4 elements

	# Intra-batch inclusive prefix sum: [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]
	vpermq	$0x90, %ymm0, %ymm1	# [a0, a0, a1, a2]
	vpand	_mask0, %ymm1, %ymm1	# [0, a0, a1, a2]
	vpaddd	%ymm1, %ymm0, %ymm0	# [a0, a0+a1, a1+a2, a2+a3]

	vpermq	$0x40, %ymm0, %ymm1	# [p0, p0, p0, p1]
	vpand	_mask2, %ymm1, %ymm1	# [0, 0, p0, p1]
	vpaddd	%ymm1, %ymm0, %ymm0	# [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

	# Add running sum to each element
	vpbroadcastq %r15, %ymm1
	vpaddd	%ymm1, %ymm0, %ymm0

	# Store results
	vmovdqu	%ymm0, (%r13)

	# Update running sum: s = last element (s + a0+a1+a2+a3)
	vpermq	$0xFF, %ymm0, %ymm1
	vmovq	%xmm1, %r15

	# Advance pointers and counter
	addq	$32, %r12
	addq	$32, %r13
	subq	$4, %r14

	jmp	.Lmain_loop

.Ltail:
	testq	%r14, %r14
	jz		.Ldone
.Ltail_loop:
	movq	(%r12), %rax
	addq	%rax, %r15
	movq	%r15, (%r13)
	addq	$8, %r12
	addq	$8, %r13
	decq	%r14
	jnz	.Ltail_loop

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	ret

	.size prefix_sum, .-prefix_sum
