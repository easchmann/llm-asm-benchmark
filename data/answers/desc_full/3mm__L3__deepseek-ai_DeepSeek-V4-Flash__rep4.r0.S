/* mm3: Multiply (A*B) * (C*D) and store in G */
	.globl mm3
	.text

mm3:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	subq	$8, %rsp          /* align stack */

	/* Save arguments into callee-saved registers to free up more */
	movq	%rdi, %r12        /* ni */
	movq	%rsi, %r13        /* nj */
	movq	%rdx, %r14        /* nk */
	movq	%rcx, %r15        /* nl */
	/* nice to have: keep nm and base pointers in callee-saved too */
	movq	%r8,  %rbx        /* nm */
	movq	%r9,  %rbp        /* E */

	/* offsets for other pointer arguments (because sysv only gives 6) */
	/* they are on the stack after return address + our push region */
	movq	16(%rsp), %rax    /* A (since we pushed 6*8=48 bytes + our 8 = 56 overhead) */
	movq	%rax, 0(%rsp)     /* temp store */
	movq	24(%rsp), %rax    /* B */
	movq	%rax, 8(%rsp)
	movq	32(%rsp), %rax    /* F */
	movq	%rax, 16(%rsp)
	movq	40(%rsp), %rax    /* C */
	movq	%rax, 24(%rsp)
	movq	48(%rsp), %rax    /* D */
	movq	%rax, 32(%rsp)
	movq	56(%rsp), %rax    /* G */
	movq	%rax, 40(%rsp)

	/* Now: 
	   r12=ni, r13=nj, r14=nk, r15=nl, rbx=nm,
	   rbp=E (output of A*B)
	   0(%rsp)=A, 8(%rsp)=B, 16(%rsp)=F, 24(%rsp)=C, 32(%rsp)=D, 40(%rsp)=G
	 */

	/* ----------- Step 1: Compute E = A * B   (ni x nk)*(nk x nj) -> ni x nj */
	/* Zero E */
	xorl	%eax, %eax
	movq	%rdi, %rsi          /* ni */
	mulq	%r13                /* ni*nj */
	movq	%rax, %rcx
	leaq	(%rbp), %rdi
	xorps	%xmm0, %xmm0
	testq	%rcx, %rcx
	jz	.skip_zero_e
	rep stosq             /* clobbers rdi, rcx, rax — uses rdi advanced */
	/* note: rep stosq sets rdi to end — we need to reset rbp usage later */
	movq	%r9, %rbp           /* restore E base again */

.skip_zero_e:
	/* Double-loop over output: ni rows, nj cols */
	xorl	%r8d, %r8d          /* i = 0 */
.L_i_loop1:
	xorl	%r9d, %r9d          /* j = 0 */
.L_j_loop1:
	/* compute E[i*nj + j] = sum_k A[i*nk + k] * B[k*nj + j] */
	xorps	%xmm0, %xmm0        /* accumulator, 2 doubles later */
	xorl	%r10d, %r10d        /* k index */

	/* load pointers */
	movq	0(%rsp), %rax       /* A */
	movq	8(%rsp), %rcx       /* B */
	imulq	%r12, %r8, %rdx     /* i*nk maybe? Actually careful: use i */
	/* Compute row offset A: i * nk * 8 + k*8 */
	/* We'll do loop with pointers */

	movq	%r8, %r11           /* i */
	imulq	%r14, %r11          /* i*nk */
	leaq	(%rax,%r11,8), %r11 /* A + i*nk*8 */

	movq	%r9, %rcx2          /* j */
	imulq	%r13, %rcx2         /* j*nj? Wait we need B[k*nj + j] -> column offset = j*8 per row of B with stride nj*8 */
	/* Better: B is nk x nj, row stride = nj*8, column j offset = j*8 */
	movq	%r9, %rdi           /* j */
	leaq	(%rcx,%rdi,8), %rbx2 /* B + j*8  (will increment by nj*8 per k) */
	addq	%r13, %rbx2         /* stride in elements? Actually better: save base */

	xorl	%ecx, %ecx
.L_k_loop1:
	/* Accumulate A[i*nk+k] * B[k*nj+j]
	   A_row + k*8 , B_col_ptr  (B_col_ptr advances + nj*8 per k)
	 */
	movsd	(%r11,%rcx,8), %xmm1   /* A[i*nk+k] */
	movsd	(%rbx2), %xmm2         /* B[k*nj+j] */
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	/* advance B pointer: to next row (k+1), same col */
	addq	%r13, %rbx2            /* + nj * 8 */
	incq	%rcx
	cmpq	%r14, %rcx
	jl	.L_k_loop1

	/* store E[i*nj+j] */
	movq	%r8, %rax               /* i */
	imulq	%r13, %rax              /* i*nj */
	addq	%r9, %rax               /* + j */
	movsd	%xmm0, (%rbp,%rax,8)

	incq	%r9
	cmpq	%r13, %r9
	jl	.L_j_loop1

	incq	%r8
	cmpq	%r12, %r8
	jl	.L_i_loop1

	/* ----------- Step 2: Compute F = C * D   (nj x nm)*(nm x nl) -> nj x nl */
	/* F is at original arg (stack+32) — we have it in 16(%rsp) */
	movq	16(%rsp), %r9        /* F base */

	/* Zero F */
	leaq	(%r9), %rdi
	movq	%r13, %rax          /* nj */
	imulq	%r15, %rax          /* nj * nl */
	movq	%rax, %rcx
	xorps	%xmm0, %xmm0
	testq	%rcx, %rcx
	jz	.skip_zero_f
	rep stosq
	movq	16(%rsp), %r9       /* restore F base */

.skip_zero_f:
	/* Loops: i=0..nj-1, j=0..nl-1 */
	xorl	%r8d, %r8d
.L_i_loop2:
	xorl	%r10d, %r10d        /* j */
.L_j_loop2:
	xorps	%xmm0, %xmm0
	xorl	%r11d, %r11d        /* k (index into nm) */

	movq	24(%rsp), %rax      /* C */
	movq	32(%rsp), %rcx      /* D */

	/* C row i * nm */
	movq	%r8, %rdx
	imulq	%rbx, %rdx          /* i*nm */
	leaq	(%rax,%rdx,8), %rsi  /* C_row_i */

	/* D col j: D[k*nl + j] => address D + (k*nl + j)*8 */
	movq	%r10, %rdx          /* j */
	leaq	(%rcx,%rdx,8), %rdi  /* D + j*8 */
	/* but that's k=0 only; for k loop we add nl*8 each step */

	movq	%rbx, %rcx          /* nm counter */
	xorl	%edx, %edx
.L_k_loop2:
	movsd	(%rsi,%rdx,8), %xmm1   /* C[i*nm + k] */
	movsd	(%rdi), %xmm2          /* D[k*nl + j] */
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	addq	%r15, %rdi             /* + nl*8 */
	incq	%rdx
	cmpq	%rbx, %rdx
	jl	.L_k_loop2

	/* store F[i*nl + j] */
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

	/* ----------- Step 3: G = E * F   (ni x nj)*(nj x nl) -> ni x nl */
	movq	40(%rsp), %rax      /* G */
	/* loops: i=0..ni-1, j=0..nl-1 */
	xorl	%r8d, %r8d
.L_i_loop3:
	xorl	%r10d, %r10d        /* j */
.L_j_loop3:
	xorps	%xmm0, %xmm0
	xorl	%r11d, %r11d        /* k (0..nj-1) */

	/* E row i * nj */
	movq	%r8, %rdx
	imulq	%r13, %rdx          /* i*nj */
	leaq	(%rbp,%rdx,8), %rsi   /* E_row_i (rbp still points to E) */

	/* F col j: start at F + j*8 */
	movq	10(%rsp), %r9       /* F base */
	leaq	(%r9,%r10,8), %rdi   /* F + j*8 */
	movq	%r13, %rcx          /* nj counter */
	xorl	%edx, %edx
.L_k_loop3:
	movsd	(%rsi,%rdx,8), %xmm1   /* E[i*nj + k] */
	movsd	(%rdi), %xmm2          /* F[k*nl + j] */
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	addq	%r15, %rdi             /* advance + nl*8 */
	incq	%rdx
	cmpq	%rcx, %rdx
	jl	.L_k_loop3

	/* store G[i*nl + j] */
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

	addq	$8, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
