	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	/* Load the seventh argument, r, from the stack. */
	movq	8(%rsp), %r10

	/* r11 is the largest multiple of four not exceeding m. */
	movq	%rdi, %r11
	andq	$-4, %r11

	/* Clear s, whose initial contents are undefined. */
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax
.Lclear_s_vector:
	cmpq	%r11, %rax
	jge	.Lclear_s_scalar
	vmovupd	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lclear_s_vector

.Lclear_s_scalar:
	cmpq	%rdi, %rax
	jge	.Lrow_loop
	vmovsd	%xmm0, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lclear_s_scalar

.Lrow_loop:
	/* ymm2 accumulates q[i]; ymm3 contains r[i] in every lane. */
	vxorpd	%ymm2, %ymm2, %ymm2
	vbroadcastsd	(%r10), %ymm3
	xorl	%eax, %eax

.Lcolumn_vector:
	cmpq	%r11, %rax
	jge	.Lreduce_dot

	/* Accumulate four products of A[i][j..j+3] and p[j..j+3]. */
	vmovupd	(%rdx,%rax,8), %ymm1
	vmulpd	(%r9,%rax,8), %ymm1, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2

	/* Add A[i][j..j+3] * r[i] to s[j..j+3]. */
	vmulpd	%ymm3, %ymm1, %ymm5
	vaddpd	(%rcx,%rax,8), %ymm5, %ymm5
	vmovupd	%ymm5, (%rcx,%rax,8)

	addq	$4, %rax
	jmp	.Lcolumn_vector

.Lreduce_dot:
	/* Reduce the four double-precision accumulators to xmm2[63:0]. */
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

.Lcolumn_scalar:
	cmpq	%rdi, %rax
	jge	.Lfinish_row

	vmovsd	(%rdx,%rax,8), %xmm1

	/* q[i] += A[i][j] * p[j]. */
	vmulsd	(%r9,%rax,8), %xmm1, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	/* s[j] += A[i][j] * r[i]. */
	vmulsd	%xmm3, %xmm1, %xmm5
	vaddsd	(%rcx,%rax,8), %xmm5, %xmm5
	vmovsd	%xmm5, (%rcx,%rax,8)

	incq	%rax
	jmp	.Lcolumn_scalar

.Lfinish_row:
	vmovsd	%xmm2, (%r8)

	/* Advance to the next matrix row and next r/q elements. */
	leaq	(%rdx,%rdi,8), %rdx
	addq	$8, %r10
	addq	$8, %r8
	decq	%rsi
	jnz	.Lrow_loop

	vzeroupper
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
