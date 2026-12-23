	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Long-lived values. */
	vmovapd	%xmm0, %xmm14		/* alpha */
	vmovapd	%xmm1, %xmm15		/* beta */
	movq	%rdi, %r12		/* n */
	movq	%rsi, %r13		/* original A base */
	leaq	(, %r12, 8), %r14	/* row stride: 8*n bytes */
	movq	16(%rbp), %rbx		/* w */
	movq	24(%rbp), %r15		/* x */

	movq	%r13, %rdi		/* current A row */
	movq	%r12, %rsi
	andq	$-4, %rsi		/* nv = n & ~3 */

	testq	%r12, %r12
	jle	.Lreturn

	/*
	 * Phase 1: A = A + u1*v1^T + u2*v2^T.
	 * rdi = current row, rax = i, r11 = j.
	 */
	xorl	%eax, %eax
.Lphase1_row:
	vbroadcastsd	(%rdx, %rax, 8), %ymm6	/* u1[i] */
	vbroadcastsd	(%r8, %rax, 8), %ymm7	/* u2[i] */
	xorl	%r11d, %r11d

.Lphase1_vector_test:
	cmpq	%rsi, %r11
	jge	.Lphase1_tail_test

	vmovupd	(%rdi, %r11, 8), %ymm0
	vmovupd	(%rcx, %r11, 8), %ymm1
	vmovupd	(%r9, %r11, 8), %ymm2
	vmulpd	%ymm6, %ymm1, %ymm1
	vmulpd	%ymm7, %ymm2, %ymm2
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdi, %r11, 8)

	addq	$4, %r11
	jmp	.Lphase1_vector_test

.Lphase1_tail_test:
	cmpq	%r12, %r11
	jge	.Lphase1_next_row

	vmovsd	(%rdi, %r11, 8), %xmm0
	vmovsd	(%rcx, %r11, 8), %xmm1
	vmovsd	(%r9, %r11, 8), %xmm2
	vmulsd	%xmm6, %xmm1, %xmm1
	vmulsd	%xmm7, %xmm2, %xmm2
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi, %r11, 8)

	incq	%r11
	jmp	.Lphase1_tail_test

.Lphase1_next_row:
	addq	%r14, %rdi
	incq	%rax
	cmpq	%r12, %rax
	jl	.Lphase1_row

	/*
	 * Phase 2: accumulate x += beta*A^T*y.
	 * rdx = y, and the A row pointer is restarted at A.
	 */
	movq	32(%rbp), %rdx		/* y */
	movq	40(%rbp), %rcx		/* z, used after the accumulation */
	movq	%r13, %rdi
	xorl	%eax, %eax

.Lphase2_row:
	vmovsd	(%rdx, %rax, 8), %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0	/* beta*y[i] */
	vbroadcastsd	%xmm0, %ymm6
	xorl	%r11d, %r11d

.Lphase2_vector_test:
	cmpq	%rsi, %r11
	jge	.Lphase2_tail_test

	vmovupd	(%rdi, %r11, 8), %ymm0
	vmovupd	(%r15, %r11, 8), %ymm1
	vmulpd	%ymm6, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%r15, %r11, 8)

	addq	$4, %r11
	jmp	.Lphase2_vector_test

.Lphase2_tail_test:
	cmpq	%r12, %r11
	jge	.Lphase2_next_row

	vmovsd	(%rdi, %r11, 8), %xmm0
	vmulsd	%xmm6, %xmm0, %xmm0
	vmovsd	(%r15, %r11, 8), %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r15, %r11, 8)

	incq	%r11
	jmp	.Lphase2_tail_test

.Lphase2_next_row:
	addq	%r14, %rdi
	incq	%rax
	cmpq	%r12, %rax
	jl	.Lphase2_row

	/* Add z to the now-accumulated x. */
	xorl	%r11d, %r11d

.Lphase2_z_vector_test:
	cmpq	%rsi, %r11
	jge	.Lphase2_z_tail_test

	vmovupd	(%r15, %r11, 8), %ymm0
	vmovupd	(%rcx, %r11, 8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r15, %r11, 8)

	addq	$4, %r11
	jmp	.Lphase2_z_vector_test

.Lphase2_z_tail_test:
	cmpq	%r12, %r11
	jge	.Lphase3_initialize

	vmovsd	(%r15, %r11, 8), %xmm0
	vmovsd	(%rcx, %r11, 8), %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r15, %r11, 8)

	incq	%r11
	jmp	.Lphase2_z_tail_test

	/*
	 * Phase 3: w[i] += alpha * dot(A[i,:], x).
	 * x is final at this point.
	 */
.Lphase3_initialize:
	movq	%r13, %rdi
	xorl	%eax, %eax

.Lphase3_row:
	vxorpd	%ymm0, %ymm0, %ymm0	/* packed dot-product accumulator */
	xorl	%r11d, %r11d

.Lphase3_vector_test:
	cmpq	%rsi, %r11
	jge	.Lphase3_reduce

	vmovupd	(%rdi, %r11, 8), %ymm1
	vmovupd	(%r15, %r11, 8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	addq	$4, %r11
	jmp	.Lphase3_vector_test

.Lphase3_reduce:
	/* Reduce four packed lanes to the scalar in xmm0. */
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lphase3_tail_test:
	cmpq	%r12, %r11
	jge	.Lphase3_store

	vmovsd	(%rdi, %r11, 8), %xmm1
	vmovsd	(%r15, %r11, 8), %xmm2
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	incq	%r11
	jmp	.Lphase3_tail_test

.Lphase3_store:
	vmulsd	%xmm14, %xmm0, %xmm0
	vmovsd	(%rbx, %rax, 8), %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rbx, %rax, 8)

	addq	%r14, %rdi
	incq	%rax
	cmpq	%r12, %rax
	jl	.Lphase3_row

.Lreturn:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	gemver, .-gemver

	.section	.note.GNU-stack,"",@progbits
