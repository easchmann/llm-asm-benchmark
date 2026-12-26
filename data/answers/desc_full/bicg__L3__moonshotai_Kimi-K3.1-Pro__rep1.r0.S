	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	# The seventh argument, r, is passed on the stack.
	movq	8(%rsp), %r10
	pushq	%r12

	# Initialize all m elements of s to zero.
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%rcx, %rax
	movq	%rdi, %r11
	shrq	$2, %r11
	jz	.Lzero_tail_setup

	.p2align	4
.Lzero_vector:
	vmovupd	%ymm0, (%rax)
	addq	$32, %rax
	decq	%r11
	jne	.Lzero_vector

.Lzero_tail_setup:
	movq	%rdi, %r11
	andq	$3, %r11
	jz	.Lzero_done

.Lzero_tail:
	vmovsd	%xmm0, (%rax)
	addq	$8, %rax
	decq	%r11
	jne	.Lzero_tail

.Lzero_done:
	xorl	%r11d, %r11d		# i = 0
	movq	%rdx, %r12		# pointer to current row of A

	.p2align	4
.Lrow_loop:
	# ymm0 accumulates q[i], and ymm5 holds r[i] in every lane.
	vxorpd	%ymm0, %ymm0, %ymm0
	vbroadcastsd	(%r10,%r11,8), %ymm5

	xorl	%edx, %edx		# j = 0
	movq	%rdi, %rax
	shrq	$2, %rax		# number of four-element blocks
	jz	.Lhorizontal_sum

	.p2align	4
.Lcolumn_vector:
	vmovupd	(%r12), %ymm1		# A[i][j..j+3]
	vmovupd	(%r9,%rdx,8), %ymm2	# p[j..j+3]

	# Accumulate four partial products for q[i].
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	# s[j] += A[i][j] * r[i], for four consecutive j values.
	vmovupd	(%rcx,%rdx,8), %ymm3
	vmulpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx,%rdx,8)

	addq	$32, %r12
	addq	$4, %rdx
	decq	%rax
	jne	.Lcolumn_vector

.Lhorizontal_sum:
	# Reduce the four q[i] partial sums to the low lane of xmm0.
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	.p2align	4
.Lcolumn_tail:
	cmpq	%rdi, %rdx
	jae	.Lstore_q

	vmovsd	(%r12), %xmm1

	# q[i] += A[i][j] * p[j]
	vmulsd	(%r9,%rdx,8), %xmm1, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	# s[j] += A[i][j] * r[i]
	vmovsd	(%rcx,%rdx,8), %xmm3
	vmulsd	%xmm5, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx,%rdx,8)

	incq	%rdx
	addq	$8, %r12
	jmp	.Lcolumn_tail

.Lstore_q:
	vmovsd	%xmm0, (%r8,%r11,8)
	incq	%r11
	cmpq	%rsi, %r11
	jne	.Lrow_loop

	vzeroupper
	popq	%r12
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
