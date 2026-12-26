	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	# The seventh argument, r, is passed on the stack.
	movq	8(%rsp), %r10

	# r11 = m rounded down to a multiple of four.
	movq	%rdi, %r11
	andq	$-4, %r11

	# Initialize s[0..m) to zero.
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax
	testq	%r11, %r11
	je	.Lzero_tail

.Lzero_vector:
	vmovupd	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	cmpq	%r11, %rax
	jb	.Lzero_vector

.Lzero_tail:
	cmpq	%rdi, %rax
	jae	.Lrow_loop
	movq	$0, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lzero_tail

	# Process one row of A at a time:
	#   q[i] = dot(A[i,*], p)
	#   s[j] += A[i,j] * r[i]
	#
	# rdx advances through A, r10 through r, and r8 through q.
.Lrow_loop:
	vxorpd	%ymm2, %ymm2, %ymm2
	vbroadcastsd	(%r10), %ymm3
	xorl	%eax, %eax

	testq	%r11, %r11
	je	.Lreduce_q

.Lcolumn_vector:
	vmovupd	(%rdx,%rax,8), %ymm0

	# Accumulate four elements of the dot product for q[i].
	vmulpd	(%r9,%rax,8), %ymm0, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm2

	# Update four elements of s.
	vmulpd	%ymm3, %ymm0, %ymm0
	vaddpd	(%rcx,%rax,8), %ymm0, %ymm0
	vmovupd	%ymm0, (%rcx,%rax,8)

	addq	$4, %rax
	cmpq	%r11, %rax
	jb	.Lcolumn_vector

.Lreduce_q:
	# Horizontally sum the four lanes of the q accumulator.
	vextractf128	$1, %ymm2, %xmm0
	vaddpd	%xmm0, %xmm2, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	# Handle the remaining zero to three columns.
.Lcolumn_tail:
	cmpq	%rdi, %rax
	jae	.Lfinish_row

	vmovsd	(%rdx,%rax,8), %xmm1
	vmulsd	(%r9,%rax,8), %xmm1, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0

	vmulsd	%xmm3, %xmm1, %xmm1
	vaddsd	(%rcx,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rcx,%rax,8)

	incq	%rax
	jmp	.Lcolumn_tail

.Lfinish_row:
	vmovsd	%xmm0, (%r8)

	leaq	(%rdx,%rdi,8), %rdx
	addq	$8, %r10
	addq	$8, %r8
	decq	%rsi
	jne	.Lrow_loop

	vzeroupper
	ret

	.size	bicg, .-bicg
	.section	.note.GNU-stack,"",@progbits
