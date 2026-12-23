	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	pushq	%rbx
	pushq	%r12

	/* RBX = matrix row stride in bytes; R12 = n rounded down to 4. */
	leaq	0(,%rdi,8), %rbx
	movq	%rdi, %r12
	andq	$-4, %r12

	/*
	 * x1[i] += dot(A[i, 0:n], y_1[0:n])
	 * RAX = i, R10 = j, R11 = current row of A.
	 */
	xorl	%eax, %eax
	movq	%r9, %r11

.Lx1_outer:
	cmpq	%rdi, %rax
	jge	.Lx1_done

	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%r10d, %r10d

.Lx1_vector:
	cmpq	%r12, %r10
	jge	.Lx1_reduce

	vmovupd	(%r11,%r10,8), %ymm1
	vmovupd	(%rcx,%r10,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	addq	$4, %r10
	jmp	.Lx1_vector

.Lx1_reduce:
	/* Reduce the four double-precision lanes to XMM0[63:0]. */
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lx1_tail:
	cmpq	%rdi, %r10
	jge	.Lx1_store

	vmovsd	(%r11,%r10,8), %xmm1
	vmulsd	(%rcx,%r10,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	incq	%r10
	jmp	.Lx1_tail

.Lx1_store:
	vaddsd	(%rsi,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi,%rax,8)

	addq	%rbx, %r11
	incq	%rax
	jmp	.Lx1_outer

.Lx1_done:
	/*
	 * x2[i] += sum_j A[j,i] * y_2[j]
	 * Handle four consecutive output columns at a time.
	 */
	xorl	%eax, %eax

.Lx2_vector_outer:
	cmpq	%r12, %rax
	jge	.Lx2_tail_test

	vmovupd	(%rdx,%rax,8), %ymm0
	leaq	(%r9,%rax,8), %r11
	xorl	%r10d, %r10d

.Lx2_vector_inner:
	cmpq	%rdi, %r10
	jge	.Lx2_vector_store

	vmovupd	(%r11), %ymm1
	vbroadcastsd	(%r8,%r10,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	addq	%rbx, %r11
	incq	%r10
	jmp	.Lx2_vector_inner

.Lx2_vector_store:
	vmovupd	%ymm0, (%rdx,%rax,8)
	addq	$4, %rax
	jmp	.Lx2_vector_outer

	/* Handle the remaining zero to three output columns. */
.Lx2_tail_test:
	cmpq	%rdi, %rax
	jge	.Ldone

	vmovsd	(%rdx,%rax,8), %xmm0
	leaq	(%r9,%rax,8), %r11
	xorl	%r10d, %r10d

.Lx2_tail_inner:
	cmpq	%rdi, %r10
	jge	.Lx2_tail_store

	vmovsd	(%r11), %xmm1
	vmulsd	(%r8,%r10,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	addq	%rbx, %r11
	incq	%r10
	jmp	.Lx2_tail_inner

.Lx2_tail_store:
	vmovsd	%xmm0, (%rdx,%rax,8)
	incq	%rax
	jmp	.Lx2_tail_test

.Ldone:
	vzeroupper
	popq	%r12
	popq	%rbx
	ret
	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits
