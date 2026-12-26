	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Preserve the arguments in their steady-state registers. */
	movq	%rdi, %r12		/* r12 = m */
	movq	%rsi, %r13		/* r13 = n */
	movq	%rdx, %r14		/* r14 = current A row */
	movq	%rcx, %rbx		/* rbx = s */
	movq	16(%rbp), %r15		/* r15 = current element of r */

	andq	$-4, %rdi		/* rdi = vec_m = m rounded down to 4 */
	movq	%r12, %rsi
	shlq	$3, %rsi		/* rsi = row stride, 8*m */

	/* Initialize all m elements of s to zero. */
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax

.Lzero_vector_test:
	cmpq	%rax, %rdi
	jle	.Lzero_scalar_test
	vmovupd	%ymm0, (%rbx,%rax,8)
	addq	$4, %rax
	jmp	.Lzero_vector_test

.Lzero_scalar_test:
	cmpq	%rax, %r12
	jle	.Lrow_loop
	movq	$0, (%rbx,%rax,8)
	incq	%rax
	jmp	.Lzero_scalar_test

	/* n is at least one, so enter the row body directly. */
.Lrow_loop:
	vbroadcastsd (%r15), %ymm4	/* r[i] in every lane */
	vxorpd	%ymm3, %ymm3, %ymm3	/* four-lane q accumulator */
	xorl	%eax, %eax		/* j = 0 */

.Lrow_vector_test:
	cmpq	%rax, %rdi
	jle	.Lreduce_q

	vmovupd	(%r14,%rax,8), %ymm0	/* A[i,j..j+3] */
	vmovupd	(%r9,%rax,8), %ymm1	/* p[j..j+3] */

	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm3, %ymm3

	vmulpd	%ymm4, %ymm0, %ymm2	/* A values times r[i] */
	vmovupd	(%rbx,%rax,8), %ymm5
	vaddpd	%ymm2, %ymm5, %ymm5
	vmovupd	%ymm5, (%rbx,%rax,8)

	addq	$4, %rax
	jmp	.Lrow_vector_test

.Lreduce_q:
	/* Reduce the four q accumulator lanes to one scalar in xmm6. */
	vextractf128 $1, %ymm3, %xmm0
	vaddpd	%xmm0, %xmm3, %xmm3
	vunpckhpd %xmm3, %xmm3, %xmm0
	vaddsd	%xmm0, %xmm3, %xmm6

.Lrow_scalar_test:
	cmpq	%rax, %r12
	jle	.Lstore_q

	vmovsd	(%r14,%rax,8), %xmm0	/* A[i,j] */

	vmulsd	(%r9,%rax,8), %xmm0, %xmm1
	vaddsd	%xmm1, %xmm6, %xmm6

	vmulsd	%xmm4, %xmm0, %xmm2	/* low lane of xmm4 is r[i] */
	vaddsd	(%rbx,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%rbx,%rax,8)

	incq	%rax
	jmp	.Lrow_scalar_test

.Lstore_q:
	vmovsd	%xmm6, (%r8)

	addq	%rsi, %r14		/* next row of A */
	addq	$8, %r15		/* next r[i] */
	addq	$8, %r8			/* next q[i] */
	decq	%r13
	jnz	.Lrow_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	bicg, .-bicg
	.section	.note.GNU-stack,"",@progbits
