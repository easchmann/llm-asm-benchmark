	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	/* RBX = rows remaining, R14 = matrix row stride in bytes. */
	movq	%rdi, %rbx
	movq	%r9, %r12
	leaq	(,%rdi,8), %r14

	/* R10 = n rounded down to a multiple of four. */
	movq	%rdi, %r10
	andq	$-4, %r10

	/* First pass: x1[i] += sum_j A[i*n+j] * y_1[j]. */
.Lx1_row:
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%r13d, %r13d

.Lx1_vector_loop:
	cmpq	%r10, %r13
	jge	.Lx1_reduce
	vmovupd	(%r12,%r13,8), %ymm1
	vmovupd	(%rcx,%r13,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r13
	jmp	.Lx1_vector_loop

.Lx1_reduce:
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lx1_scalar_loop:
	cmpq	%rdi, %r13
	jge	.Lx1_store
	vmovsd	(%r12,%r13,8), %xmm1
	vmulsd	(%rcx,%r13,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r13
	jmp	.Lx1_scalar_loop

.Lx1_store:
	vaddsd	(%rsi), %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi)
	addq	%r14, %r12
	addq	$8, %rsi
	decq	%rbx
	jnz	.Lx1_row

	/* Second pass: x2[i] += sum_j A[j*n+i] * y_2[j]. */
	xorl	%r11d, %r11d

.Lx2_vector_test:
	cmpq	%r10, %r11
	jge	.Lx2_scalar_test

	/* Compute four consecutive outputs, with contiguous matrix loads. */
	vmovupd	(%rdx,%r11,8), %ymm0
	leaq	(%r9,%r11,8), %r12
	movq	%r8, %rcx
	xorl	%r13d, %r13d

.Lx2_vector_inner:
	cmpq	%rdi, %r13
	jge	.Lx2_vector_store
	vmovupd	(%r12), %ymm1
	vbroadcastsd (%rcx), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	%r14, %r12
	addq	$8, %rcx
	incq	%r13
	jmp	.Lx2_vector_inner

.Lx2_vector_store:
	vmovupd	%ymm0, (%rdx,%r11,8)
	addq	$4, %r11
	jmp	.Lx2_vector_test

.Lx2_scalar_test:
	cmpq	%rdi, %r11
	jge	.Lmvt_done

	vmovsd	(%rdx,%r11,8), %xmm0
	leaq	(%r9,%r11,8), %r12
	movq	%r8, %rcx
	xorl	%r13d, %r13d

.Lx2_scalar_inner:
	cmpq	%rdi, %r13
	jge	.Lx2_scalar_store
	vmovsd	(%r12), %xmm1
	vmulsd	(%rcx), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	%r14, %r12
	addq	$8, %rcx
	incq	%r13
	jmp	.Lx2_scalar_inner

.Lx2_scalar_store:
	vmovsd	%xmm0, (%rdx,%r11,8)
	incq	%r11
	jmp	.Lx2_scalar_test

.Lmvt_done:
	vzeroupper
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	mvt, .-mvt

	.section .note.GNU-stack,"",@progbits
