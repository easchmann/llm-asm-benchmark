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

	# Main loop: process 4 elements at a time
	movq	%r14, %rax
	shrq	$2, %rax		# rax = n / 4

.Lmain_loop:
	testq	%rax, %rax
	jz	.Lremainder

	# Load 4 elements
	vmovdqu	(%r12), %ymm0		# ymm0 = [a0, a1, a2, a3]

	# Compute local inclusive prefix: [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]
	vpsrldq	$8, %ymm0, %ymm1	# ymm1 = [0, a0, a1, a2]
	vpaddq	%ymm1, %ymm0, %ymm0	# ymm0 = [a0, a0+a1, a1+a2, a2+a3]
	vpsrldq	$16, %ymm0, %ymm1	# ymm1 = [0, 0, a0, a0+a1]
	vpaddq	%ymm1, %ymm0, %ymm0	# ymm0 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

	# Add running sum to all lanes
	vmovq	%r15, %xmm1		# xmm1 = s (low 64 bits)
	vpbroadcastq %xmm1, %ymm1	# ymm1 = [s, s, s, s]
	vpaddq	%ymm1, %ymm0, %ymm0	# ymm0 = [a0+s, ..., sum4+s]

	# Store results
	vmovdqu	%ymm0, (%r13)

	# Update running sum: new_s = sum4 + s = last lane of ymm0
	vextracti128 $1, %ymm0, %xmm1	# xmm1 = upper 128 bits of ymm0
	vpextrq	$1, %xmm1, %r15		# r15 = upper 64 bits of xmm1

	# Advance pointers
	addq	$32, %r12
	addq	$32, %r13
	decq	%rax
	jmp	.Lmain_loop

.Lremainder:
	# Handle remaining 0-3 elements one at a time
	movq	%r14, %rax
	andq	$3, %rax		# rax = n mod 4

	testq	%rax, %rax
	jz	.Ldone

.Lscalar_loop:
	movq	(%r12), %rcx
	addq	%rcx, %r15
	movq	%r15, (%r13)
	addq	$8, %r12
	addq	$8, %r13
	decq	%rax
	jnz	.Lscalar_loop

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	ret

	.size prefix_sum, .-prefix_sum
