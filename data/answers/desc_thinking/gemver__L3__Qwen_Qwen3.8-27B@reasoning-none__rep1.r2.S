/* x86-64 assembly implementation of gemver */
/* System V AMD64 ABI, Linux */

	.text
	.globl gemver
	.type gemver, @function

gemver:
	pushq	%rbp
	movq	%rsp, %rbp
	subq	$48, %rsp

	/*
	 * Save caller-saved registers and argument pointers.
	 * Arguments (System V ABI):
	 *   %rdi = n
	 *   %xmm0 = alpha
	 *   %xmm1 = beta
	 *   %rsi = A
	 *   %rdx = u1
	 *   %rcx = v1
	 *   %r8  = u2
	 *   %r9  = v2
	 *   stack[0] = w
	 *   stack[1] = x
	 *   stack[2] = y
	 *   stack[3] = z
	 */

	/* Save callee-saved registers */
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Save arguments to local variables */
	movq	%rdi, -8(%rbp)    /* n */
	movsd	%xmm0, -16(%rbp)  /* alpha */
	movsd	%xmm1, -24(%rbp)  /* beta */
	movq	%rsi, -32(%rbp)   /* A */
	movq	%rdx, -40(%rbp)   /* u1 */
	movq	%rcx, -48(%rbp)   /* v1 */
	movq	%r8, -56(%rbp)    /* u2 */
	movq	%r9, -64(%rbp)    /* v2 */

	/* Load stack arguments */
	/* After 4 pushes (rbx,r12,r13,r14,r15) = 40 bytes, plus 48 bytes local space */
	/* Original stack args are at rbp+16 (return addr at rbp+8? No...) */
	/* Let me recalculate: rbp points to saved rbp. */
	/* rsp after sub rsp,48: local area is 48 bytes below rbp */
	/* Then 5 more pushes (rbx,r12,r13,r14,r15) = 40 bytes */
	/* So original rsp (before push rbp) is at rbp + 8 (return addr) */
	/* The stack arguments w,x,y,z are at original_rsp + 8, 16, 24, 32 */
	/* original_rsp = rbp + 8 (since we pushed rbp, so rbp now points to saved rbp,
	/* and the return address is at rbp+8) */
	/* But we've pushed 5 more registers, so those are at rbp-8, rbp-16, etc. */
	/* The stack args are at rbp+16, rbp+24, rbp+32, rbp+40 */

	movq	%rbp, %rax
	addq	$16, %rax
	movq	0(%rax), -72(%rbp)   /* w */
	movq	8(%rax), -80(%rbp)   /* x */
	movq	16(%rax), -88(%rbp)  /* y */
	movq	24(%rax), -96(%rbp)  /* z */

	/* Load n into register */
	movq	-8(%rbp), %r11       /* r11 = n */

	/*
	 * Step 1: A += outer(u1,v1) + outer(u2,v2)
	 * For i in 0..n-1:
	 *   For j in 0..n-1:
	 *     A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
	 */

	movq	-32(%rbp), %rbx      /* rbx = A */
	movq	-40(%rbp), %r12      /* r12 = u1 */
	movq	-48(%rbp), %r13      /* r13 = v1 */
	movq	-56(%rbp), %r14      /* r14 = u2 */
	movq	-64(%rbp), %r15      /* r15 = v2 */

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

	movq	-80(%rbp), %r10      /* r10 = x */
	movq	-96(%rbp), %r9       /* r9 = z */
	movq	-88(%rbp), %r8       /* r8 = y */
	movsd	-24(%rbp), %xmm1    /* xmm1 = beta */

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
	movsd	0(%r8, %rcx, 8), %xmm6  /* y[j] */
	mulsd	%xmm6, %xmm5
	addsd	%xmm5, %xmm4

	incl	%rcx
	jmp	.L_step2_j
.L_step2_j_done:

	/* x[i] = x[i] + z[i] + beta * xmm4 */
	movsd	0(%r10, %rax, 8), %xmm5   /* x[i] */
	addsd	0(%r9, %rax, 8), %xmm5    /* x[i] + z[i] */
	mulsd	%xmm1, %xmm4              /* beta * (A^T*y)[i] */
	addsd	%xmm4, %xmm5
	movsd	%xmm5, 0(%r10, %rax, 8)

	incl	%rax
	jmp	.L_step2_i
.L_step2_done:

	/*
	 * Step 3: w[i] = w[i] + alpha * (A * x)[i]
	 * (A * x)[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
	 */

	movq	-72(%rbp), %r10      /* r10 = w */
	movsd	-16(%rbp), %xmm0    /* xmm0 = alpha */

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
	movsd	0(%r10, %rcx, 8), %xmm6   /* Wait, r10 is w, not x! */

	/* I need x, which was in r10 before. Let me reload x. */
	/* Actually I used r10 for x in step 2, but now I need x for step 3. */
	/* Let me save x pointer. I'll reload from stack. */

.L_step3_j_fix:
	movq	-80(%rbp), %r12      /* r12 = x (reload) */
	movsd	0(%rsi, %rcx, 8), %xmm5   /* A[i*n+j] */
	movsd	0(%r12, %rcx, 8), %xmm6   /* x[j] */
	mulsd	%xmm6, %xmm5
	addsd	%xmm5, %xmm4

	incl	%rcx
	jmp	.L_step3_j
.L_step3_j_done:

	/* w[i] = w[i] + alpha * xmm4 */
	movsd	0(%r10, %rax, 8), %xmm5   /* w[i] */
	mulsd	%xmm0, %xmm4              /* alpha * (A*x)[i] */
	addsd	%xmm4, %xmm5
	movsd	%xmm5, 0(%r10, %rax, 8)

	incl	%rax
	jmp	.L_step3_i
.L_step3_done:

	/* Epilogue */
	addq	$40, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	addq	$48, %rsp
	popq	%rbp
	ret

	.size gemver, .-gemver
