	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	# Load the seventh argument, r, from the stack.
	movq	8(%rsp), %r10

	# r11 = m rounded down to a multiple of four.
	movq	%rdi, %r11
	andq	$-4, %r11

	# Clear s[0..m-1].
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax
	testq	%r11, %r11
	je	.Lclear_tail

.Lclear_vector:
	vmovups	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	cmpq	%r11, %rax
	jb	.Lclear_vector

.Lclear_tail:
	cmpq	%rdi, %rax
	jae	.Lrow_start

.Lclear_scalar:
	vmovsd	%xmm0, (%rcx,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jb	.Lclear_scalar

.Lrow_start:
	# ymm2 accumulates q[i]; ymm3 contains r[i] in every lane.
	vxorpd	%ymm2, %ymm2, %ymm2
	vbroadcastsd	(%r10), %ymm3
	xorl	%eax, %eax
	testq	%r11, %r11
	je	.Lreduce_dot

.Lrow_vector:
	vmovupd	(%rdx,%rax,8), %ymm4

	# Accumulate four products into the dot product.
	vmulpd	(%r9,%rax,8), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	# Update four elements of s.
	vmulpd	%ymm3, %ymm4, %ymm4
	vaddpd	(%rcx,%rax,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%rcx,%rax,8)

	addq	$4, %rax
	cmpq	%r11, %rax
	jb	.Lrow_vector

.Lreduce_dot:
	# Reduce the four dot-product accumulators to xmm2[0].
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2

	cmpq	%rdi, %rax
	jae	.Lstore_q

.Lrow_scalar:
	vmovsd	(%rdx,%rax,8), %xmm4

	# Add A[i][j] * p[j] to the dot product.
	vmulsd	(%r9,%rax,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2

	# s[j] += r[i] * A[i][j].
	vmulsd	%xmm3, %xmm4, %xmm4
	vaddsd	(%rcx,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%rcx,%rax,8)

	incq	%rax
	cmpq	%rdi, %rax
	jb	.Lrow_scalar

.Lstore_q:
	vmovsd	%xmm2, (%r8)

	# Advance to the next row and its corresponding r/q elements.
	leaq	(%rdx,%rdi,8), %rdx
	addq	$8, %r10
	addq	$8, %r8
	decq	%rsi
	jne	.Lrow_start

	vzeroupper
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
