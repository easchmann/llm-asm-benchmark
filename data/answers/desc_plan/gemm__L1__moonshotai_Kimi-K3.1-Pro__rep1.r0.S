	.text
	.globl	gemm
	.type	gemm, @function
gemm:
	pushq	%r12
	pushq	%r13
	pushq	%r14

	# Row pitches in bytes and the vector-column bound.
	movq	%rsi, %r12
	shlq	$3, %r12
	movq	%rdx, %r13
	shlq	$3, %r13
	movq	%rsi, %r14
	andq	$-4, %r14

	# Replicate beta; its low lane is also used for scalar tails.
	vbroadcastsd	%xmm1, %ymm1

.Lrow_loop:
	# Scale the current C row by beta.
	xorl	%eax, %eax

.Lscale_vector_loop:
	cmpq	%r14, %rax
	jae	.Lscale_tail
	vmovupd	(%rcx,%rax,8), %ymm3
	vmulpd	%ymm1, %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lscale_vector_loop

.Lscale_tail:
	cmpq	%rsi, %rax
	jae	.Lscale_done
	vmovsd	(%rcx,%rax,8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lscale_tail

.Lscale_done:
	# Accumulate all nk products into the scaled C row.
	xorl	%r10d, %r10d
	movq	%r9, %r11

.Lk_loop:
	# a = alpha * A[i][k], replicated for vector accumulation.
	vmulsd	(%r8,%r10,8), %xmm0, %xmm2
	vbroadcastsd	%xmm2, %ymm2
	xorl	%eax, %eax

.Lacc_vector_loop:
	cmpq	%r14, %rax
	jae	.Lacc_tail
	vmovupd	(%r11,%rax,8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vmovupd	(%rcx,%rax,8), %ymm4
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lacc_vector_loop

.Lacc_tail:
	cmpq	%rsi, %rax
	jae	.Lacc_done
	vmovsd	(%r11,%rax,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vmovsd	(%rcx,%rax,8), %xmm4
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lacc_tail

.Lacc_done:
	incq	%r10
	addq	%r12, %r11
	cmpq	%rdx, %r10
	jne	.Lk_loop

	# Advance to the next rows of C and A.
	addq	%r12, %rcx
	addq	%r13, %r8
	decq	%rdi
	jnz	.Lrow_loop

	popq	%r14
	popq	%r13
	popq	%r12
	vzeroupper
	ret
	.size	gemm, .-gemm

	.section	.note.GNU-stack,"",@progbits
