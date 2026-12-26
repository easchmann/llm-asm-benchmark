	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		/* n */
	movq	%rsi, %rbx		/* original A base */
	movq	%r12, %rbp
	shlq	$3, %rbp		/* row stride: 8*n bytes */
	movq	56(%rsp), %r13		/* w */
	movq	64(%rsp), %r14		/* x */
	movq	72(%rsp), %r15		/* y */

	vmovapd	%xmm0, %xmm14		/* preserve scalar alpha */
	vbroadcastsd	%xmm1, %ymm15	/* beta in every lane */

	movq	%r12, %r10
	andq	$-4, %r10		/* V = 4*floor(n/4) */

	testq	%r12, %r12
	jle	.Lgemver_epilogue

	/*
	 * Fused pass: update each row of A, then add that row's
	 * contributions to x.  rsi is the current A row pointer.
	 */
	xorl	%edi, %edi		/* r = 0 */
.Lgemver_a_row:
	vbroadcastsd	(%rdx,%rdi,8), %ymm12	/* u1[r] */
	vbroadcastsd	(%r8,%rdi,8), %ymm13	/* u2[r] */
	vbroadcastsd	(%r15,%rdi,8), %ymm11	/* y[r] */
	xorl	%eax, %eax		/* c = 0 */

.Lgemver_a_vector_test:
	cmpq	%r10, %rax
	jge	.Lgemver_a_scalar_test

	vmovupd	(%rsi,%rax,8), %ymm0
	vmovupd	(%rcx,%rax,8), %ymm1
	vmulpd	%ymm1, %ymm12, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	(%r9,%rax,8), %ymm1
	vmulpd	%ymm1, %ymm13, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%rsi,%rax,8)

	/* x[c..c+3] += ((beta * A_new) * y[r]) */
	vmulpd	%ymm0, %ymm15, %ymm1
	vmulpd	%ymm11, %ymm1, %ymm1
	vmovupd	(%r14,%rax,8), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r14,%rax,8)

	addq	$4, %rax
	jmp	.Lgemver_a_vector_test

.Lgemver_a_scalar_test:
	cmpq	%r12, %rax
	jge	.Lgemver_a_row_done

	vmovsd	(%rsi,%rax,8), %xmm0
	vmovsd	(%rcx,%rax,8), %xmm1
	vmulsd	%xmm1, %xmm12, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	(%r9,%rax,8), %xmm1
	vmulsd	%xmm1, %xmm13, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi,%rax,8)

	vmulsd	%xmm0, %xmm15, %xmm1
	vmulsd	%xmm11, %xmm1, %xmm1
	vmovsd	(%r14,%rax,8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%r14,%rax,8)

	incq	%rax
	jmp	.Lgemver_a_scalar_test

.Lgemver_a_row_done:
	incq	%rdi
	addq	%rbp, %rsi
	cmpq	%r12, %rdi
	jl	.Lgemver_a_row

	/* x[c] += z[c] */
	movq	80(%rsp), %r15		/* z */
	xorl	%eax, %eax

.Lgemver_z_vector_test:
	cmpq	%r10, %rax
	jge	.Lgemver_z_scalar_test

	vmovupd	(%r14,%rax,8), %ymm0
	vmovupd	(%r15,%rax,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r14,%rax,8)

	addq	$4, %rax
	jmp	.Lgemver_z_vector_test

.Lgemver_z_scalar_test:
	cmpq	%r12, %rax
	jge	.Lgemver_z_done

	vmovsd	(%r14,%rax,8), %xmm0
	vmovsd	(%r15,%rax,8), %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r14,%rax,8)

	incq	%rax
	jmp	.Lgemver_z_scalar_test

.Lgemver_z_done:
	/* Scalar w pass, preserving the specified accumulation order. */
	movq	%rbx, %rsi
	xorl	%edi, %edi		/* i = 0 */

.Lgemver_w_row:
	vmovsd	(%r13,%rdi,8), %xmm2	/* accumulator = w[i] */
	xorl	%eax, %eax		/* j = 0 */

.Lgemver_w_dot_test:
	cmpq	%r12, %rax
	jge	.Lgemver_w_dot_done

	vmovsd	(%rsi,%rax,8), %xmm0
	vmulsd	%xmm0, %xmm14, %xmm0	/* alpha * A[i,j] */
	vmovsd	(%r14,%rax,8), %xmm1
	vmulsd	%xmm1, %xmm0, %xmm0	/* ... * x[j] */
	vaddsd	%xmm0, %xmm2, %xmm2

	incq	%rax
	jmp	.Lgemver_w_dot_test

.Lgemver_w_dot_done:
	vmovsd	%xmm2, (%r13,%rdi,8)
	incq	%rdi
	addq	%rbp, %rsi
	cmpq	%r12, %rdi
	jl	.Lgemver_w_row

.Lgemver_epilogue:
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
