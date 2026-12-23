	.globl mm3
	.text

mm3:
	/* Save callee-saved registers */
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	subq	$64, %rsp   /* space for saving stack args and alignment */

	/* Save register arguments */
	movq	%rdi, %r12   /* ni */
	movq	%rsi, %r13   /* nj */
	movq	%rdx, %r14   /* nk */
	movq	%rcx, %r15   /* nl */
	movq	%r8,  %rbx   /* nm */
	movq	%r9,  %rbp   /* E */

	/* Retrieve stack arguments. After push 6 regs (48 bytes) and sub $64,
	   %rsp is at offset 112 from original (%rsp before any push).
	   Original stack args:
	   at +8: A
	   +16: B
	   +24: F
	   +32: C
	   +40: D
	   +48: G
	*/
	movq	112+8(%rsp), %rax   /* A */
	movq	%rax, 0(%rsp)
	movq	112+16(%rsp), %rax  /* B */
	movq	%rax, 8(%rsp)
	movq	112+24(%rsp), %rax  /* F */
	movq	%rax, 16(%rsp)
	movq	112+32(%rsp), %rax  /* C */
	movq	%rax, 24(%rsp)
	movq	112+40(%rsp), %rax  /* D */
	movq	%rax, 32(%rsp)
	movq	112+48(%rsp), %rax  /* G */
	movq	%rax, 40(%rsp)

	/* ---------- Step 1: E = A * B  (ni x nk) * (nk x nj) -> ni x nj */
	/* Zero E */
	movq	%r12, %rax
	imulq	%r13, %rax
	movq	%rax, %rcx
	movq	%rbp, %rdi
	xorps	%xmm0, %xmm0
	testq	%rcx, %rcx
	jz	.skip_zero_e
	rep stosq
	movq	%r9, %rbp         /* restore E (in case %r9 was clobbered, but we kept it in %rbp) */
.skip_zero_e:

	xorl	%r8d, %r8d        /* i = 0 */
.L_i_loop1:
	xorl	%r9d, %r9d        /* j = 0 */
.L_j_loop1:
	xorps	%xmm0, %xmm0

	movq	0(%rsp), %rax     /* A */
	movq	8(%rsp), %rcx     /* B */

	/* A_row = A + i*nk*8 */
	movq	%r8, %rdx
	imulq	%r14, %rdx
	leaq	(%rax,%rdx,8), %rsi

	/* B_col = B + j*8, advance by nj*8 per k */
	movq	%r9, %rdx
	leaq	(%rcx,%rdx,8), %rdi

	xorl	%r10d, %r10d
.L_k_loop1:
	movsd	(%rsi,%r10,8), %xmm1   /* A[i*nk+k] */
	movsd	(%rdi), %xmm2           /* B[k*nj+j] */
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	addq	%r13, %rdi              /* advance + nj*8 */
	incq	%r10
	cmpq	%r14, %r10
	jl	.L_k_loop1

	/* store E[i*nj+j] */
	movq	%r8, %rax
	imulq	%r13, %rax
	addq	%r9, %rax
	movsd	%xmm0, (%rbp,%rax,8)

	incq	%r9
	cmpq	%r13, %r9
	jl	.L_j_loop1
	incq	%r8
	cmpq	%r12, %r8
	jl	.L_i_loop1

	/* ---------- Step 2: F = C * D  (nj x nm) * (nm x nl) -> nj x nl */
	movq	16(%rsp), %r9     /* F base */

	/* Zero F */
	movq	%r13, %rax
	imulq	%r15, %rax
	movq	%rax, %rcx
	movq	%r9, %rdi
	xorps	%xmm0, %xmm0
	testq	%rcx, %rcx
	jz	.skip_zero_f
	rep stosq
	movq	16(%rsp), %r9
.skip_zero_f:

	xorl	%r8d, %r8d        /* i = 0 */
.L_i_loop2:
	xorl	%r10d, %r10d      /* j = 0 */
.L_j_loop2:
	xorps	%xmm0, %xmm0

	movq	24(%rsp), %rax    /* C */
	movq	32(%rsp), %rcx    /* D */

	/* C_row = C + i*nm*8 */
	movq	%r8, %rdx
	imulq	%rbx, %rdx
	leaq	(%rax,%rdx,8), %rsi

	/* D_col = D + j*8, advance by nl*8 per k */
	movq	%r10, %rdx
	leaq	(%rcx,%rdx,8), %rdi

	xorl	%r11d, %r11d
.L_k_loop2:
	movsd	(%rsi,%r11,8), %xmm1   /* C[i*nm+k] */
	movsd	(%rdi), %xmm2           /* D[k*nl+j] */
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	addq	%r15, %rdi              /* advance + nl*8 */
	incq	%r11
	cmpq	%rbx, %r11
	jl	.L_k_loop2

	/* store F[i*nl+j] */
	movq	%r8, %rax
	imulq	%r15, %rax
	addq	%r10, %rax
	movsd	%xmm0, (%r9,%rax,8)

	incq	%r10
	cmpq	%r15, %r10
	jl	.L_j_loop2
	incq	%r8
	cmpq	%r13, %r8
	jl	.L_i_loop2

	/* ---------- Step 3: G = E * F  (ni x nj) * (nj x nl) -> ni x nl */
	movq	40(%rsp), %rax    /* G */

	xorl	%r8d, %r8d        /* i = 0 */
.L_i_loop3:
	xorl	%r10d, %r10d      /* j = 0 */
.L_j_loop3:
	xorps	%xmm0, %xmm0

	/* E_row = E + i*nj*8 */
	movq	%r8, %rdx
	imulq	%r13, %rdx
	leaq	(%rbp,%rdx,8), %rsi

	/* F_col = F + j*8, advance by nl*8 per k */
	movq	16(%rsp), %rdi
	movq	%r10, %rdx
	leaq	(%rdi,%rdx,8), %rdi

	xorl	%r11d, %r11d
.L_k_loop3:
	movsd	(%rsi,%r11,8), %xmm1   /* E[i*nj+k] */
	movsd	(%rdi), %xmm2           /* F[k*nl+j] */
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	addq	%r15, %rdi              /* advance + nl*8 */
	incq	%r11
	cmpq	%r13, %r11
	jl	.L_k_loop3

	/* store G[i*nl+j] */
	movq	%r8, %rax
	imulq	%r15, %rax
	addq	%r10, %rax
	movq	40(%rsp), %rcx
	movsd	%xmm0, (%rcx,%rax,8)

	incq	%r10
	cmpq	%r15, %r10
	jl	.L_j_loop3
	incq	%r8
	cmpq	%r12, %r8
	jl	.L_i_loop3

	addq	$64, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
