	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	/* Seventh argument (r) is passed on the stack. */
	movq	8(%rsp), %r10

	vxorpd	%ymm0, %ymm0, %ymm0

	/* Initialize s[0..m-1] to zero. */
	xorl	%eax, %eax
	movq	%rdi, %r11
	andq	$-4, %r11
.Lzero_vectors:
	cmpq	%r11, %rax
	jae	.Lzero_tail
	vmovupd	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lzero_vectors

.Lzero_tail:
	cmpq	%rdi, %rax
	jae	.Lzero_done
	vmovsd	%xmm0, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lzero_tail

.Lzero_done:
	/*
	 * rsi  = number of rows remaining
	 * rdx  = current row of A
	 * r8   = current output element of q
	 * r10  = current input element of r
	 */
.Lrow_loop:
	vxorpd	%ymm1, %ymm1, %ymm1	/* vector accumulator for q[i] */
	vbroadcastsd	(%r10), %ymm2

	xorl	%eax, %eax		/* j */
	movq	%rdi, %r11
	andq	$-4, %r11

.Lcolumn_vectors:
	cmpq	%r11, %rax
	jae	.Lreduce_q

	vmovupd	(%rdx,%rax,8), %ymm3	/* A[i,j..j+3] */
	vmovupd	(%r9,%rax,8), %ymm4	/* p[j..j+3] */
	vmulpd	%ymm3, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1

	vmovupd	(%rcx,%rax,8), %ymm5
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm5, %ymm5
	vmovupd	%ymm5, (%rcx,%rax,8)

	addq	$4, %rax
	jmp	.Lcolumn_vectors

.Lreduce_q:
	/* Sum the four lanes of ymm1 into the low double of xmm1. */
	vextractf128	$1, %ymm1, %xmm3
	vaddpd	%xmm3, %xmm1, %xmm1
	vunpckhpd	%xmm1, %xmm1, %xmm3
	vaddsd	%xmm3, %xmm1, %xmm1

.Lcolumn_tail:
	cmpq	%rdi, %rax
	jae	.Lrow_done

	vmovsd	(%rdx,%rax,8), %xmm3
	vmovsd	(%r9,%rax,8), %xmm4
	vmulsd	%xmm3, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm1, %xmm1

	vmovsd	(%rcx,%rax,8), %xmm5
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm5, %xmm5
	vmovsd	%xmm5, (%rcx,%rax,8)

	incq	%rax
	jmp	.Lcolumn_tail

.Lrow_done:
	vmovsd	%xmm1, (%r8)
	addq	$8, %r8
	addq	$8, %r10
	leaq	(%rdx,%rdi,8), %rdx
	decq	%rsi
	jnz	.Lrow_loop

	vzeroupper
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
