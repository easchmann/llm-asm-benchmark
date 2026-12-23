	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	# The seventh argument, r, is passed on the stack.
	movq	8(%rsp), %r10

	# Zero s[0..m-1], four doubles at a time where possible.
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax
	movq	%rdi, %r11
	andq	$-4, %r11

.Lzero_s_vector:
	cmpq	%r11, %rax
	jae	.Lzero_s_scalar
	vmovupd	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lzero_s_vector

.Lzero_s_scalar:
	cmpq	%rdi, %rax
	jae	.Lrows_ready
	vmovsd	%xmm0, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lzero_s_scalar

.Lrows_ready:
	testq	%rsi, %rsi
	jle	.Ldone

.Lrow_loop:
	# ymm0 accumulates four independent partial sums for q[i].
	# ymm3 holds r[i] in every lane.
	vxorpd	%ymm0, %ymm0, %ymm0
	vbroadcastsd	(%r10), %ymm3

	xorl	%eax, %eax
	movq	%rdi, %r11
	andq	$-4, %r11

.Linner_vector:
	cmpq	%r11, %rax
	jae	.Lreduce_q

	# Load four adjacent elements of the current row of A.
	vmovupd	(%rdx,%rax,8), %ymm1

	# q partial sums: A[i,j] * p[j].
	vmovupd	(%r9,%rax,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	# s[j] += r[i] * A[i,j].
	vmulpd	%ymm3, %ymm1, %ymm1
	vmovupd	(%rcx,%rax,8), %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1
	vmovupd	%ymm1, (%rcx,%rax,8)

	addq	$4, %rax
	jmp	.Linner_vector

.Lreduce_q:
	# Reduce the four q partial sums to the low double of xmm0.
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Linner_scalar:
	cmpq	%rdi, %rax
	jae	.Lstore_q

	vmovsd	(%rdx,%rax,8), %xmm1

	# q[i] += A[i,j] * p[j].
	vmovsd	(%r9,%rax,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	# s[j] += r[i] * A[i,j].  The low lane of xmm3 is r[i].
	vmulsd	%xmm3, %xmm1, %xmm1
	vaddsd	(%rcx,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rcx,%rax,8)

	incq	%rax
	jmp	.Linner_scalar

.Lstore_q:
	vmovsd	%xmm0, (%r8)

	# Advance q, r, and A to the next row.
	addq	$8, %r8
	addq	$8, %r10
	leaq	(%rdx,%rdi,8), %rdx

	decq	%rsi
	jne	.Lrow_loop

.Ldone:
	vzeroupper
	ret

	.size	bicg, .-bicg
	.section	.note.GNU-stack,"",@progbits
