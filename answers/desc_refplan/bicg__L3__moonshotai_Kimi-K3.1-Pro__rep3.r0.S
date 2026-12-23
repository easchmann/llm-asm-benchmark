	.text
	.globl bicg
	.type bicg, @function
bicg:
	# Load the seventh argument, r, from the stack.
	movq	8(%rsp), %r10

	# r11 = m rounded down to a multiple of four.
	movq	%rdi, %r11
	andq	$-4, %r11

	# Clear s[0..m-1].
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax

.Lclear_vector:
	cmpq	%r11, %rax
	jae	.Lclear_scalar
	vmovupd	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lclear_vector

.Lclear_scalar:
	cmpq	%rdi, %rax
	jae	.Lrow_loop
	vmovsd	%xmm0, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lclear_scalar

.Lrow_loop:
	# ymm2 accumulates q[i]; ymm3 holds r[i] in every lane.
	vxorpd	%ymm2, %ymm2, %ymm2
	vbroadcastsd	(%r10), %ymm3
	xorl	%eax, %eax

.Lrow_vector:
	cmpq	%r11, %rax
	jae	.Lreduce_dot

	vmovupd	(%rdx,%rax,8), %ymm4

	# Accumulate A[i][j..j+3] * p[j..j+3].
	vmulpd	(%r9,%rax,8), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	# Accumulate A[i][j..j+3] * r[i] into s.
	vmulpd	%ymm3, %ymm4, %ymm4
	vaddpd	(%rcx,%rax,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%rcx,%rax,8)

	addq	$4, %rax
	jmp	.Lrow_vector

.Lreduce_dot:
	# Reduce the four double-precision lanes of ymm2.
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2

.Lrow_scalar:
	cmpq	%rdi, %rax
	jae	.Lstore_q

	vmovsd	(%rdx,%rax,8), %xmm4

	# Scalar dot-product tail.
	vmulsd	(%r9,%rax,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2

	# Scalar s tail.
	vmulsd	%xmm3, %xmm4, %xmm4
	vaddsd	(%rcx,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%rcx,%rax,8)

	incq	%rax
	jmp	.Lrow_scalar

.Lstore_q:
	vmovsd	%xmm2, (%r8)

	# Advance to the next matrix row and next r/q elements.
	leaq	(%rdx,%rdi,8), %rdx
	addq	$8, %r10
	addq	$8, %r8
	decq	%rsi
	jne	.Lrow_loop

	vzeroupper
	ret
	.size bicg, .-bicg

	.section .note.GNU-stack,"",@progbits
