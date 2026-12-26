	.text
	.globl	mm3
	.type	mm3, @function
mm3:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %r15		/* r15 = ni */
	mov	%rsi, %r14		/* r14 = nj */
	mov	%rdx, %r13		/* r13 = nk */
	mov	%rcx, %r12		/* r12 = nl */
	mov	%r8,  %rbp		/* rbp = nm */
	mov	%r9,  %r11		/* r11 = E  */

	movq	 96(%rsp), %rax		/* A */
	movq	%rax, 56(%rsp)
	movq	104(%rsp), %rax		/* B */
	movq	%rax, 48(%rsp)
	movq	112(%rsp), %r10		/* F */
	movq	120(%rsp), %rax		/* C */
	movq	%rax, 40(%rsp)
	movq	128(%rsp), %rax		/* D */
	movq	%rax, 32(%rsp)
	movq	136(%rsp), %r9		/* G */

	/* ---- E = A * B  (ni x nk)*(nk x nj) ---- */
	xor	%rdi, %rdi
.Li1:
	xor	%rsi, %rsi
.Lk1:
	mov	%rdi, %rax
	imul	%r13, %rax
	add	%rsi, %rax
	movsd	56(%rsp)(%rax,8), %xmm0		/* A[i][k] */
	mov	%rsi, %rax
	imul	%r14, %rax			/* k*nj */
	mov	%rdi, %rcx
	imul	%r14, %rcx			/* i*nj */
	xor	%rdx, %rdx
.Lj1:
	movsd	48(%rsp)(%rax,%rdx,8), %xmm1	/* B[k][j] */
	mulsd	%xmm0, %xmm1
	addsd	%xmm1, (%r11,%rcx,8)		/* E[i][j] */
	inc	%rcx
	inc	%rdx
	cmp	%r14, %rdx
	jl	.Lj1
	inc	%rsi
	cmp	%r13, %rsi
	jl	.Lk1
	inc	%rdi
	cmp	%r15, %rdi
	jl	.Li1

	/* ---- F = C * D  (nj x nm)*(nm x nl) ---- */
	xor	%rdi, %rdi
.Li2:
	xor	%rsi, %rsi
.Lk2:
	mov	%rdi, %rax
	imul	%rbp, %rax
	add	%rsi, %rax
	movsd	40(%rsp)(%rax,8), %xmm0		/* C[i][k] */
	mov	%rsi, %rax
	imul	%r12, %rax			/* k*nl */
	mov	%rdi, %rcx
	imul	%r12, %rcx			/* i*nl */
	xor	%rdx, %rdx
.Lj2:
	movsd	32(%rsp)(%rax,%rdx,8), %xmm1	/* D[k][j] */
	mulsd	%xmm0, %xmm1
	addsd	%xmm1, (%r10,%rcx,8)		/* F[i][j] */
	inc	%rcx
	inc	%rdx
	cmp	%r12, %rdx
	jl	.Lj2
	inc	%rsi
	cmp	%rbp, %rsi
	jl	.Lk2
	inc	%rdi
	cmp	%r14, %rdi
	jl	.Li2

	/* ---- G = E * F  (ni x nj)*(nj x nl) ---- */
	xor	%rdi, %rdi
.Li3:
	xor	%rsi, %rsi
.Lk3:
	mov	%rdi, %rax
	imul	%r14, %rax
	add	%rsi, %rax
	movsd	(%r11,%rax,8), %xmm0		/* E[i][k] */
	mov	%rsi, %rax
	imul	%r12, %rax			/* k*nl */
	mov	%rdi, %rcx
	imul	%r12, %rcx			/* i*nl */
	xor	%rdx, %rdx
.Lj3:
	leaq	(%rax,%rdx), %r8
	movsd	(%r10,%r8,8), %xmm1		/* F[k][j] */
	mulsd	%xmm0, %xmm1
	leaq	(%rcx,%rdx), %r8
	addsd	%xmm1, (%r9,%r8,8)		/* G[i][j] */
	inc	%rdx
	cmp	%r12, %rdx
	jl	.Lj3
	inc	%rsi
	cmp	%r14, %rsi
	jl	.Lk3
	inc	%rdi
	cmp	%r15, %rdi
	jl	.Li3

	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	mm3, .-mm3
