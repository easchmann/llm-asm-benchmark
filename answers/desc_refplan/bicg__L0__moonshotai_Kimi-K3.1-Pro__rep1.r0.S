	.text
	.globl	bicg
	.type	bicg, @function
	.p2align	4
bicg:
	/* Load the seventh argument, r. */
	movq	8(%rsp), %r10

	/* r11 = number of columns handled by the four-wide vector loop. */
	movq	%rdi, %r11
	andq	$-4, %r11

	/* Clear s[0..m-1]. */
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax
	cmpq	%r11, %rax
	jge	.Lclear_s_tail

.Lclear_s_vector:
	vmovupd	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	cmpq	%r11, %rax
	jl	.Lclear_s_vector

.Lclear_s_tail:
	cmpq	%rdi, %rax
	jge	.Lrow_loop
	movq	$0, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lclear_s_tail

	.p2align	4
.Lrow_loop:
	/* Accumulate q[i] in ymm2 and broadcast r[i] into ymm3. */
	vxorpd	%ymm2, %ymm2, %ymm2
	vbroadcastsd	(%r10), %ymm3
	xorl	%eax, %eax
	cmpq	%r11, %rax
	jge	.Lreduce_q

.Lrow_vector:
	vmovupd	(%rdx,%rax,8), %ymm4

	/* q partial sums: A[i][j..j+3] * p[j..j+3]. */
	vmulpd	(%r9,%rax,8), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	/* s[j..j+3] += A[i][j..j+3] * r[i]. */
	vmulpd	%ymm3, %ymm4, %ymm4
	vaddpd	(%rcx,%rax,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%rcx,%rax,8)

	addq	$4, %rax
	cmpq	%r11, %rax
	jl	.Lrow_vector

.Lreduce_q:
	/* Reduce the four double-precision partial sums to xmm2[0]. */
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vpermilpd	$1, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

.Lrow_tail:
	cmpq	%rdi, %rax
	jge	.Lstore_q

	vmovsd	(%rdx,%rax,8), %xmm4

	/* q[i] += A[i][j] * p[j]. */
	vmulsd	(%r9,%rax,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2

	/* s[j] += A[i][j] * r[i]. */
	vmulsd	%xmm3, %xmm4, %xmm4
	vaddsd	(%rcx,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%rcx,%rax,8)

	incq	%rax
	jmp	.Lrow_tail

.Lstore_q:
	vmovsd	%xmm2, (%r8)

	/* Advance to the next matrix row and next r/q elements. */
	leaq	(%rdx,%rdi,8), %rdx
	addq	$8, %r10
	addq	$8, %r8
	decq	%rsi
	jne	.Lrow_loop

	vzeroupper
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
