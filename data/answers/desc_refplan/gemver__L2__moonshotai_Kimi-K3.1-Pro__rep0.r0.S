	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Stack arguments after the five pushes. */
	movq	48(%rsp), %r10		/* w */
	movq	56(%rsp), %r11		/* x */
	movq	64(%rsp), %rbx		/* y */
	movq	72(%rsp), %r12		/* z */

	movq	%rdi, %r15
	andq	$-4, %r15		/* number of columns in the vector part */

	/*
	 * Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j].
	 * r13 is the current row of A and r14 is the row index.
	 */
	movq	%rsi, %r13
	xorl	%r14d, %r14d
.L_a_row:
	cmpq	%rdi, %r14
	jae	.L_a_done

	vbroadcastsd	(%rdx,%r14,8), %ymm2	/* u1[i] */
	vbroadcastsd	(%r8,%r14,8), %ymm3	/* u2[i] */
	xorl	%eax, %eax

.L_a_vector:
	cmpq	%r15, %rax
	jae	.L_a_tail

	vmovupd	(%r13,%rax,8), %ymm4
	vmovupd	(%rcx,%rax,8), %ymm5
	vmulpd	%ymm5, %ymm2, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4

	vmovupd	(%r9,%rax,8), %ymm6
	vmulpd	%ymm6, %ymm3, %ymm6
	vaddpd	%ymm6, %ymm4, %ymm4
	vmovupd	%ymm4, (%r13,%rax,8)

	addq	$4, %rax
	jmp	.L_a_vector

.L_a_tail:
	cmpq	%rdi, %rax
	jae	.L_a_next_row

	vmovsd	(%r13,%rax,8), %xmm4
	vmovsd	(%rcx,%rax,8), %xmm5
	vmulsd	%xmm5, %xmm2, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4

	vmovsd	(%r9,%rax,8), %xmm5
	vmulsd	%xmm5, %xmm3, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r13,%rax,8)

	incq	%rax
	jmp	.L_a_tail

.L_a_next_row:
	leaq	(%r13,%rdi,8), %r13
	incq	%r14
	jmp	.L_a_row

.L_a_done:
	/*
	 * Step 2: x += beta * A^T * y.
	 * Process one row r of A at a time, adding
	 * (beta*y[r]) * A[r][c] to x[c].
	 */
	movq	%rsi, %r13
	xorl	%r14d, %r14d
.L_at_row:
	cmpq	%rdi, %r14
	jae	.L_at_done

	vmulsd	(%rbx,%r14,8), %xmm1, %xmm2
	vbroadcastsd	%xmm2, %ymm2		/* beta*y[r] */
	xorl	%eax, %eax

.L_at_vector:
	cmpq	%r15, %rax
	jae	.L_at_tail

	vmovupd	(%r11,%rax,8), %ymm3
	vmovupd	(%r13,%rax,8), %ymm4
	vmulpd	%ymm4, %ymm2, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%r11,%rax,8)

	addq	$4, %rax
	jmp	.L_at_vector

.L_at_tail:
	cmpq	%rdi, %rax
	jae	.L_at_next_row

	vmovsd	(%r11,%rax,8), %xmm3
	vmovsd	(%r13,%rax,8), %xmm4
	vmulsd	%xmm4, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	%xmm3, (%r11,%rax,8)

	incq	%rax
	jmp	.L_at_tail

.L_at_next_row:
	leaq	(%r13,%rdi,8), %r13
	incq	%r14
	jmp	.L_at_row

.L_at_done:
	/* Step 3: x += z. */
	xorl	%eax, %eax
.L_xz_vector:
	cmpq	%r15, %rax
	jae	.L_xz_tail

	vmovupd	(%r11,%rax,8), %ymm2
	vmovupd	(%r12,%rax,8), %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vmovupd	%ymm2, (%r11,%rax,8)

	addq	$4, %rax
	jmp	.L_xz_vector

.L_xz_tail:
	cmpq	%rdi, %rax
	jae	.L_xz_done

	vmovsd	(%r11,%rax,8), %xmm2
	vmovsd	(%r12,%rax,8), %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r11,%rax,8)

	incq	%rax
	jmp	.L_xz_tail

.L_xz_done:
	/*
	 * Step 4: w[i] += alpha * dot(A[i][:], x).
	 * Four vector lanes are accumulated independently and then reduced.
	 */
	movq	%rsi, %r13
	xorl	%r14d, %r14d
.L_w_row:
	cmpq	%rdi, %r14
	jae	.L_w_done

	vxorpd	%ymm2, %ymm2, %ymm2
	xorl	%eax, %eax

.L_w_vector:
	cmpq	%r15, %rax
	jae	.L_w_reduce

	vmovupd	(%r13,%rax,8), %ymm3
	vmovupd	(%r11,%rax,8), %ymm4
	vmulpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2

	addq	$4, %rax
	jmp	.L_w_vector

.L_w_reduce:
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

.L_w_tail:
	cmpq	%rdi, %rax
	jae	.L_w_store

	vmovsd	(%r13,%rax,8), %xmm3
	vmulsd	(%r11,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

	incq	%rax
	jmp	.L_w_tail

.L_w_store:
	vmulsd	%xmm2, %xmm0, %xmm2
	vmovsd	(%r10,%r14,8), %xmm3
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r10,%r14,8)

	leaq	(%r13,%rdi,8), %r13
	incq	%r14
	jmp	.L_w_row

.L_w_done:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	gemver, .-gemver

	.section	.note.GNU-stack,"",@progbits
