/* x86-64 assembly implementation of gemver */
/* System V AMD64 ABI, Linux */

	.text
	.globl gemver
	.type gemver, @function

gemver:
	pushq	%rbp
	movq	%rsp, %rbp
	/* Save callee-saved registers */
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$32, %rsp

	/*
	 * Arguments (System V ABI):
	 *   %rdi = n
	 *   %xmm0 = alpha
	 *   %xmm1 = beta
	 *   %rsi = A
	 *   %rdx = u1
	 *   %rcx = v1
	 *   %r8  = u2
	 *   %r9  = v2
	 *   stack[0] = w  (at [rbp+24])
	 *   stack[1] = x  (at [rbp+32])
	 *   stack[2] = y  (at [rbp+40])
	 *   stack[3] = z  (at [rbp+48])
	 */

	/* Save arguments to registers */
	movq	%rdi, %r11        /* r11 = n */
	movsd	%xmm0, -8(%rbp)  /* alpha */
	movsd	%xmm1, -16(%rbp) /* beta */
	movq	%rsi, %rbx        /* rbx = A */
	movq	%rdx, %r12        /* r12 = u1 */
	movq	%rcx, %r13        /* r13 = v1 */
	movq	%r8,  %r14        /* r14 = u2 */
	movq	%r9,  %r15        /* r15 = v2 */

	/* Load stack arguments */
	movq	24(%rbp), %rcx    /* w */
	movq	32(%rbp), %r8     /* x */
	movq	40(%rbp), %r9     /* y */
	movq	48(%rbp), %r10    /* z */

	/*
	 * Step 1: A += outer(u1,v1) + outer(u2,v2)
	 * For i in 0..n-1:
	 *   For j in 0..n-1:
	 *     A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
	 */

	xorq	%rax, %rax
.L_step1_i:
	cmpq	%r11, %rax
	jge	.L_step1_done

	/* Load u1[i] and u2[i] */
	movsd	0(%r12, %rax, 8), %xmm2   /* u1[i] */
	movsd	0(%r14, %rax, 8), %xmm3   /* u2[i] */

	/* Row pointer for A[i]: &A[i*n] */
	movq	%rax, %rcx
	imulq	%r11, %rcx
	shlq	$3, %rcx
	lea	(%rbx, %rcx), %rdx       /* rdx = &A[i*n] */

	xorq	%rcx, %rcx
.L_step1_j:
	cmpq	%r11, %rcx
	jge	.L_step1_j_done

	/* Compute u1[i]*v1[j] + u2[i]*v2[j] */
	movsd	0(%r13, %rcx, 8), %xmm4   /* v1[j] */
	movsd	0(%r15, %rcx, 8), %xmm5   /* v2[j] */

	movsd	%xmm2, %xmm6              /* copy u1[i] */
	mulsd	%xmm4, %xmm6              /* u1[i]*v1[j] */
	movsd	%xmm3, %xmm7              /* copy u2[i] */
	mulsd	%xmm5, %xmm7              /* u2[i]*v2[j] */
	addsd	%xmm7, %xmm6              /* sum */

	/* A[i*n+j] += result */
	movsd	0(%rdx, %rcx, 8), %xmm8   /* A[i*n+j] */
	addsd	%xmm6, %xmm8
	movsd	%xmm8, 0(%rdx, %rcx, 8)

	incl	%rcx
	jmp	.L_step1_j
.L_step1_j_done:

	incl	%rax
	jmp	.L_step1_i
.L_step1_done:

	/*
	 * Step 2: x[i] = x[i] + z[i] + beta * (A^T * y)[i]
	 * (A^T * y)[i] = sum_{j=0}^{n-1} A[j*n+i] * y[j]
	 */

	movq	%r8, %r10      /* r10 = x (we already have z in r10, let's use different registers) */
	movq	%r9, %r8       /* r8 = y (was x, now y) */
	movq	%r10, %r9      /* r9 = x (was z) */
	/* Wait, this is getting confusing. Let me redo the register assignments. */
	/* Let me use: r10 for x, r11 is n, and reload z, y from stack if needed */
	/* Actually, let me just use memory or keep track more carefully */

	/* Let me restart register usage:
	   rbx = A
	   r12 = u1 (no longer needed after step 1)
	   r13 = v1 (no longer needed)
	   r14 = u2 (no longer needed)
	   r15 = v2 (no longer needed)
	   r11 = n
	   rcx = w
	   r8 = x
	   r9 = y
	   r10 = z
	*/
	/* So we have: r10=z, r9=y, r8=x, rcx=w, rbx=A, r11=n */
	/* beta is at -16(%rbp), alpha at -8(%rbp) */

	xorq	%rax, %rax
.L_step2_i:
	cmpq	%r11, %rax
	jge	.L_step2_done

	/* Compute (A^T * y)[i] = sum_j A[j*n+i] * y[j] */
	xorpd	%xmm4, %xmm4
	xorq	%rcx, %rcx
.L_step2_j:
	cmpq	%r11, %rcx
	jge	.L_step2_j_done

	/* A[j*n+i] */
	movq	%rcx, %rsi
	imulq	%r11, %rsi
	addq	%rax, %rsi
	shlq	$3, %rsi
	addq	%rbx, %rsi           /* rsi = &A[j*n+i] */

	movsd	0(%rsi), %xmm5       /* A[j*n+i] */
	movsd	0(%r9, %rcx, 8), %xmm6  /* y[j] */
	mulsd	%xmm6, %xmm5
	addsd	%xmm5, %xmm4

	incl	%rcx
	jmp	.L_step2_j
.L_step2_j_done:

	/* x[i] = x[i] + z[i] + beta * (A^T*y)[i] */
	movsd	0(%r8, %rax, 8), %xmm5   /* x[i] */
	addsd	0(%r10, %rax, 8), %xmm5  /* x[i] + z[i] */
	movsd	-16(%rbp), %xmm1         /* beta */
	mulsd	%xmm1, %xmm4              /* beta * (A^T*y)[i] */
	addsd	%xmm4, %xmm5
	movsd	%xmm5, 0(%r8, %rax, 8)

	incl	%rax
	jmp	.L_step2_i
.L_step2_done:

	/*
	 * Step 3: w[i] = w[i] + alpha * (A * x)[i]
	 * (A * x)[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
	 */
	/* r10 = w, r8 = x, r11 = n, rbx = A */
	/* alpha is at -8(%rbp) */

	xorq	%rax, %rax
.L_step3_i:
	cmpq	%r11, %rax
	jge	.L_step3_done

	/* Compute (A * x)[i] = sum_j A[i*n+j] * x[j] */
	xorpd	%xmm4, %xmm4

	/* Row i of A: &A[i*n] */
	movq	%rax, %rsi
	imulq	%r11, %rsi
	shlq	$3, %rsi
	addq	%rbx, %rsi           /* rsi = &A[i*n] */

	xorq	%rcx, %rcx
.L_step3_j:
	cmpq	%r11, %rcx
	jge	.L_step3_j_done

	movsd	0(%rsi, %rcx, 8), %xmm5   /* A[i*n+j] */
	movsd	0(%r8, %rcx, 8), %xmm6   /* x[j] */
	mulsd	%xmm6, %xmm5
	addsd	%xmm5, %xmm4

	incl	%rcx
	jmp	.L_step3_j
.L_step3_j_done:

	/* w[i] = w[i] + alpha * (A*x)[i] */
	movsd	0(%r10, %rax, 8), %xmm5   /* w[i] */
	movsd	-8(%rbp), %xmm0           /* alpha */
	mulsd	%xmm0, %xmm4              /* alpha * (A*x)[i] */
	addsd	%xmm4, %xmm5
	movsd	%xmm5, 0(%r10, %rax, 8)

	incl	%rax
	jmp	.L_step3_i
.L_step3_done:

	/* Epilogue */
	addq	$32, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size gemver, .-gemver
