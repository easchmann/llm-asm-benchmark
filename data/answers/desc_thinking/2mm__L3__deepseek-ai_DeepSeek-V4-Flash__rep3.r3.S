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

	movq	16(%rbp), %r14		/* r14 = B */
	movq	24(%rbp), %r15		/* r15 = C */
	movq	32(%rbp), %rbx		/* rbx = D */

	/* Step 1: tmp = A * B */
	xorq	%r9, %r9		/* i = 0 */
.L_for_i:
	cmpq	%r10, %r9
	jge	.L_step2

	xorq	%rcx, %rcx		/* j = 0 */
.L_for_j:
	cmpq	%r11, %rcx
	jge	.L_next_i

	/* compute tmp(i,j) = sum_k A(i,k)*B(k,j) */
	xorpd	%xmm2, %xmm2		/* accumulator */
	xorq	%rdx, %rdx		/* k = 0 */
.L_for_k:
	cmpq	%r12, %rdx
	jge	.L_store_tmp

	/* Address of A(i,k) = r8 + (i*nk + k)*8 (using r8 as original tmp pointer) */
	movq	%r9, %rax
	imulq	%r12, %rax
	addq	%rdx, %rax
	shlq	$3, %rax
	movq	%rax, %rsi
	addq	%r8, %rsi		/* original A was in r9, but we need to preserve it */
	/* Wait - need to use original arguments, let me fix: */
	
	/* Actually, let me redo with clear register usage */
	
	/* Restore arguments since we clobbered r9 */
	movq	%rdi, -8(%rbp)		/* save ni */
	movq	%rsi, -16(%rbp)	/* save nj */  
	movq	%rdx, -24(%rbp)	/* save nk */
	movq	%rcx, -32(%rbp)	/* save nl */
	movq	%r8, -40(%rbp)		/* save tmp */
	movq	%r9, -48(%rbp)		/* save A */

	/* Re-load arguments properly */
	movq	-8(%rbp), %r10		/* ni */
	movq	-16(%rbp), %r11	/* nj */
	movq	-24(%rbp), %r12	/* nk */
	movq	-32(%rbp), %r13	/* nl */
	movq	-40(%rbp), %r8		/* tmp */
	movq	-48(%rbp), %r9		/* A */
	movq	16(%rbp), %r14		/* B */
	movq	24(%rbp), %r15		/* C */
	movq	32(%rbp), %rbx		/* D */

	/* Now do the actual computation */
	xorq	%rax, %rax		/* i = 0 */
.L_for_i_loop:
	cmpq	%r10, %rax
	jge	.L_step2

	xorq	%rcx, %rcx		/* j = 0 */
.L_for_j_loop:
	cmpq	%r11, %rcx
	jge	.L_next_i_loop

	xorpd	%xmm2, %xmm2		/* sum = 0 */
	xorq	%rdx, %rdx		/* k = 0 */
.L_for_k_loop:
	cmpq	%r12, %rdx
	jge	.L_store_tmp_loop

	/* A[i*nk + k] */
	movq	%rax, %rsi
	imulq	%r12, %rsi
	addq	%rdx, %rsi
	movsd	(%r9,%rsi,8), %xmm3

	/* B[k*nj + j] */
	movq	%rdx, %rsi
	imulq	%r11, %rsi
	addq	%rcx, %rsi
	movsd	(%r14,%rsi,8), %xmm4

	mulsd	%xmm4, %xmm3
	addsd	%xmm3, %xmm2

	incq	%rdx
	jmp	.L_for_k_loop

.L_store_tmp_loop:
	/* tmp[i*nj + j] = sum */
	movq	%rax, %rsi
	imulq	%r11, %rsi
	addq	%rcx, %rsi
	movsd	%xmm2, (%r8,%rsi,8)

	incq	%rcx
	jmp	.L_for_j_loop

.L_next_i_loop:
	incq	%rax
	jmp	.L_for_i_loop

.L_step2:
	/* Scale D by beta: D = beta * D */
	xorq	%rax, %rax		/* i = 0 */
.L_for_i2:
	cmpq	%r10, %rax
	jge	.L_step3

	xorq	%rcx, %rcx		/* j = 0 */
.L_for_j2:
	cmpq	%r13, %rcx
	jge	.L_next_i2

	/* D[i*nl + j] *= beta */
	movq	%rax, %rdx
	imulq	%r13, %rdx
	addq	%rcx, %rdx
	movsd	(%rbx,%rdx,8), %xmm5
	mulsd	%xmm1, %xmm5
	movsd	%xmm5, (%rbx,%rdx,8)

	incq	%rcx
	jmp	.L_for_j2

.L_next_i2:
	incq	%rax
	jmp	.L_for_i2

.L_step3:
	/* Add alpha * (tmp * C) to D */
	xorq	%rax, %rax		/* i = 0 */
.L_for_i3:
	cmpq	%r10, %rax
	jge	.L_done

	xorq	%rcx, %rcx		/* j = 0 */
.L_for_j3:
	cmpq	%r13, %rcx
	jge	.L_next_i3

	/* compute sum_m tmp(i,m)*C(m,j) */
	xorpd	%xmm6, %xmm6		/* sum = 0 */
	xorq	%rdx, %rdx		/* m = 0 */
.L_for_m:
	cmpq	%r11, %rdx
	jge	.L_add_to_D

	/* tmp[i*nj + m] */
	movq	%rax, %rsi
	imulq	%r11, %rsi
	addq	%rdx, %rsi
	movsd	(%r8,%rsi,8), %xmm7

	/* C[m*nl + j] */
	movq	%rdx, %rsi
	imulq	%r13, %rsi
	addq	%rcx, %rsi
	movsd	(%r15,%rsi,8), %xmm3

	mulsd	%xmm3, %xmm7
	addsd	%xmm7, %xmm6

	incq	%rdx
	jmp	.L_for_m

.L_add_to_D:
	/* D[i*nl + j] += alpha * sum */
	mulsd	%xmm0, %xmm6
	movq	%rax, %rdx
	imulq	%r13, %rdx
	addq	%rcx, %rdx
	movsd	(%rbx,%rdx,8), %xmm4
	addsd	%xmm6, %xmm4
	movsd	%xmm4, (%rbx,%rdx,8)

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
