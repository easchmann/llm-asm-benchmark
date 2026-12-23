	.text
	.globl	gemver
	.type	gemver, @function
	.p2align 4
gemver:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$8, %rsp

	/*
	 * Register allocation:
	 *   r12 = n
	 *   r13 = A
	 *   rbx = x
	 *   r8  = n * sizeof(double)
	 *   rsi = n rounded down to a multiple of four
	 *   xmm14 = alpha
	 *   xmm15 = beta
	 */
	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rdx, %r14		/* u1 */
	movq	%r8, %r15		/* u2 */
	movq	24(%rbp), %rbx		/* x */
	leaq	0(,%r12,8), %r8
	movq	%r12, %rsi
	andq	$-4, %rsi
	vmovapd	%xmm0, %xmm14
	vmovapd	%xmm1, %xmm15

	/* A[i,j] += u1[i]*v1[j] + u2[i]*v2[j]. */
	movq	%r13, %r11
	xorl	%r10d, %r10d
.L_A_row:
	vbroadcastsd	(%r14,%r10,8), %ymm2
	vbroadcastsd	(%r15,%r10,8), %ymm3
	xorl	%eax, %eax

	cmpq	%rsi, %rax
	jge	.L_A_tail_test
.L_A_vector:
	vmovupd	(%r11,%rax,8), %ymm4
	vmovupd	(%rcx,%rax,8), %ymm5
	vmulpd	%ymm2, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	(%r9,%rax,8), %ymm5
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r11,%rax,8)
	addq	$4, %rax
	cmpq	%rsi, %rax
	jl	.L_A_vector

.L_A_tail_test:
	cmpq	%r12, %rax
	jge	.L_A_row_done
.L_A_tail:
	vmovsd	(%r11,%rax,8), %xmm4
	vmovsd	(%rcx,%rax,8), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	(%r9,%rax,8), %xmm5
	vmulsd	%xmm3, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r11,%rax,8)
	incq	%rax
	cmpq	%r12, %rax
	jl	.L_A_tail

.L_A_row_done:
	incq	%r10
	addq	%r8, %r11
	cmpq	%r12, %r10
	jl	.L_A_row

	/*
	 * x[i] += beta*A[j,i]*y[j], followed by x[i] += z[i].
	 * Four adjacent columns are handled together while j remains
	 * sequential for every element of x.
	 */
	movq	32(%rbp), %r14		/* y */
	movq	40(%rbp), %r15		/* z */
	vbroadcastsd	%xmm15, %ymm1
	xorl	%eax, %eax

.L_x_block_test:
	cmpq	%rsi, %rax
	jge	.L_x_tail_test

	vmovupd	(%rbx,%rax,8), %ymm0
	leaq	(%r13,%rax,8), %r11
	xorl	%r10d, %r10d
.L_x_vector_j:
	vmovupd	(%r11), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vbroadcastsd	(%r14,%r10,8), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	%r8, %r11
	incq	%r10
	cmpq	%r12, %r10
	jl	.L_x_vector_j

	vmovupd	(%r15,%rax,8), %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%rbx,%rax,8)
	addq	$4, %rax
	jmp	.L_x_block_test

.L_x_tail_test:
	cmpq	%r12, %rax
	jge	.L_x_done
.L_x_tail:
	vmovsd	(%rbx,%rax,8), %xmm0
	leaq	(%r13,%rax,8), %r11
	xorl	%r10d, %r10d
.L_x_scalar_j:
	vmovsd	(%r11), %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2
	vmovsd	(%r14,%r10,8), %xmm3
	vmulsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	addq	%r8, %r11
	incq	%r10
	cmpq	%r12, %r10
	jl	.L_x_scalar_j

	vmovsd	(%r15,%rax,8), %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%rbx,%rax,8)
	incq	%rax
	cmpq	%r12, %rax
	jl	.L_x_tail

.L_x_done:
	/* w[i] += alpha*A[i,j]*x[j]. */
	movq	16(%rbp), %r15		/* w */
	movq	%r13, %r11
	xorl	%r10d, %r10d
.L_w_row:
	vmovsd	(%r15,%r10,8), %xmm0
	xorl	%eax, %eax
.L_w_j:
	vmovsd	(%r11,%rax,8), %xmm2
	vmulsd	%xmm14, %xmm2, %xmm2
	vmovsd	(%rbx,%rax,8), %xmm3
	vmulsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	incq	%rax
	cmpq	%r12, %rax
	jl	.L_w_j

	vmovsd	%xmm0, (%r15,%r10,8)
	incq	%r10
	addq	%r8, %r11
	cmpq	%r12, %r10
	jl	.L_w_row

	vzeroupper
	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	gemver, .-gemver

	.section	.note.GNU-stack,"",@progbits
