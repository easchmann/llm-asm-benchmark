	.text
	.globl mm2
	.type mm2, @function

mm2:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$8, %rsp

	/* Arguments: */
	/* rdi = ni */
	/* rsi = nj */
	/* rdx = nk */
	/* rcx = nl */
	/* xmm0 = alpha */
	/* xmm1 = beta */
	/* r8  = tmp (ni x nj) */
	/* r9  = A (ni x nk) */
	/* 16(%rbp) = B (nk x nj) */
	/* 24(%rbp) = C (nj x nl) */
	/* 32(%rbp) = D (ni x nl) */

	movq	%rdi, %r10		/* r10 = ni */
	movq	%rsi, %r11		/* r11 = nj */
	movq	%rdx, %r12		/* r12 = nk */
	movq	%rcx, %r13		/* r13 = nl */

	/* Load B, C, D pointers from stack */
	movq	16(%rbp), %r14		/* r14 = B */
	movq	24(%rbp), %r15		/* r15 = C */
	movq	32(%rbp), %rbx		/* rbx = D */

	/* Step 1: tmp = A * B  (alpha not applied yet) */
	/* tmp is ni x nj, A is ni x nk, B is nk x nj */
	xorl	%eax, %eax		/* i = 0 */
.L_for_i:
	cmpl	%r10d, %eax
	jge	.L_step2

	xorl	%ecx, %ecx		/* j = 0 */
.L_for_j:
	cmpl	%r11d, %ecx
	jge	.L_next_i

	/* compute tmp(i,j) = sum_k A(i,k)*B(k,j) */
	xorpd	%xmm2, %xmm2		/* accumulate 0.0 */
	xorl	%edx, %edx		/* k = 0 */
.L_for_k:
	cmpl	%r12d, %edx
	jge	.L_store_tmp

	/* address of A(i,k) = r9 + (i*nk + k)*8 */
	movq	%r12, %rax
	imulq	%rax, %r10		/* careful: preserve ni... */
	/* Actually compute addresses separately */
	movq	%r10, %rdi		/* save ni */
	movq	%r12, %rsi2		/* nk */
	/* Use temporary registers */

	/* We'll use stack for saving */
	subq	$16, %rsp
	movq	%rdi, 8(%rsp)
	movq	%rsi, 0(%rsp)

	/* compute A_idx = (i*nk + k)*8 */
	movq	%rdi, %rax
	imulq	%rsi, %rax
	addq	%rdx, %rax
	shlq	$3, %rax
	addq	%r9, %rax
	movsd	(%rax), %xmm3

	/* compute B_idx = (k*nj + j)*8 */
	movq	%r12, %rax
	imulq	%r11, %rax
	addq	%rdx, %rax
	imulq	%r11, %rax
	addq	%rcx, %rax
	shlq	$3, %rax
	addq	%r14, %rax
	movsd	(%rax), %xmm4

	mulsd	%xmm4, %xmm3
	addsd	%xmm3, %xmm2

	/* restore registers */
	movq	0(%rsp), %rsi
	movq	8(%rsp), %rdi
	addq	$16, %rsp

	incq	%rdx
	jmp	.L_for_k

.L_store_tmp:
	/* tmp(i,j) = r8 + (i*nj + j)*8 */
	movq	%rdi, %rax
	imulq	%r11, %rax
	addq	%rcx, %rax
	shlq	$3, %rax
	addq	%r8, %rax
	movsd	%xmm2, (%rax)

	incq	%rcx
	jmp	.L_for_j

.L_next_i:
	incq	%rax
	jmp	.L_for_i

.L_step2:
	/* Now compute D = beta*D + alpha*(tmp * C) */
	/* tmp is ni x nj, C is nj x nl, D is ni x nl */

	/* Apply beta to all D elems first */
	xorl	%eax, %eax
.L_for_i2:
	cmpl	%r10d, %eax
	jge	.L_step3

	xorl	%ecx, %ecx
.L_for_j2:
	cmpl	%r13d, %ecx
	jge	.L_next_i2

	/* D(i,j) *= beta */
	movq	%r10, %rdx
	imulq	%r13, %rdx
	addq	%rcx, %rdx
	shlq	$3, %rdx
	addq	%rbx, %rdx
	movsd	(%rdx), %xmm5
	mulsd	%xmm1, %xmm5
	movsd	%xmm5, (%rdx)

	incq	%rcx
	jmp	.L_for_j2
.L_next_i2:
	incq	%rax
	jmp	.L_for_i2

.L_step3:
	/* Now add alpha * (tmp * C) to D */
	xorl	%eax, %eax
.L_for_i3:
	cmpl	%r10d, %eax
	jge	.L_done

	xorl	%ecx, %ecx
.L_for_j3:
	cmpl	%r13d, %ecx
	jge	.L_next_i3

	/* compute sum_m tmp(i,m)*C(m,j) */
	xorpd	%xmm6, %xmm6
	xorl	%edx, %edx
.L_for_m:
	cmpl	%r11d, %edx
	jge	.L_add_to_D

	/* tmp(i,m) = r8 + (i*nj + m)*8 */
	movq	%r10, %rdi
	movq	%r11, %rsi
	movq	%rdi, %rax
	imulq	%rsi, %rax
	addq	%rdx, %rax
	shlq	$3, %rax
	addq	%r8, %rax
	movsd	(%rax), %xmm7

	/* C(m,j) = r15 + (m*nl + j)*8 */
	movq	%r11, %rax
	imulq	%r13, %rax
	addq	%rdx, %rax
	imulq	%r13, %rax
	addq	%rcx, %rax
	shlq	$3, %rax
	addq	%r15, %rax
	movsd	(%rax), %xmm3

	mulsd	%xmm3, %xmm7
	addsd	%xmm7, %xmm6

	incq	%rdx
	jmp	.L_for_m

.L_add_to_D:
	/* D(i,j) += alpha * sum */
	mulsd	%xmm0, %xmm6
	movq	%r10, %rax
	imulq	%r13, %rax
	addq	%rcx, %rax
	shlq	$3, %rax
	addq	%rbx, %rax
	movsd	(%rax), %xmm4
	addsd	%xmm6, %xmm4
	movsd	%xmm4, (%rax)

	incq	%rcx
	jmp	.L_for_j3
.L_next_i3:
	incq	%rax
	jmp	.L_for_i3

.L_done:
	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size mm2, .-mm2
