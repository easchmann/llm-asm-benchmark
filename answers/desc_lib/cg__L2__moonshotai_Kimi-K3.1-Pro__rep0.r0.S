	.text
	.globl	cg
	.type	cg, @function

/*
 * Compute q = A * src, where src is the register supplied as the macro
 * argument.  q is the third work array and is kept in %rbp.
 *
 * Stack locals:
 *   0(%rsp)   nx
 *   8(%rsp)   ny
 *  16(%rsp)   nz
 *  24(%rsp)   remaining iterations
 *  32(%rsp)   r^T r
 *  40(%rsp)   new r^T r
 *  48(%rsp)   alpha
 *  56(%rsp)   beta
 *  64(%rsp)   ny * nz
 */
	.macro	APPLY_STENCIL src
	xorl	%r8d, %r8d			/* i = 0 */
.Lstencil_i\@:
	cmpq	0(%rsp), %r8
	jge	.Lstencil_done\@
	xorl	%r9d, %r9d			/* j = 0 */
.Lstencil_j\@:
	cmpq	8(%rsp), %r9
	jge	.Lstencil_next_i\@
	xorl	%r10d, %r10d			/* k = 0 */
.Lstencil_k\@:
	cmpq	16(%rsp), %r10
	jge	.Lstencil_next_j\@

	/* idx = (i * ny + j) * nz + k */
	movq	%r8, %rax
	imulq	8(%rsp), %rax
	addq	%r9, %rax
	imulq	16(%rsp), %rax
	addq	%r10, %rax

	movsd	(\src,%rax,8), %xmm0
	mulsd	.LCsix(%rip), %xmm0		/* 6 * src[idx] */

	/* i-1 neighbor */
	testq	%r8, %r8
	jz	.Lstencil_no_iminus\@
	movq	%rax, %rdx
	subq	64(%rsp), %rdx
	movsd	(\src,%rdx,8), %xmm1
	subsd	%xmm1, %xmm0
.Lstencil_no_iminus\@:

	/* i+1 neighbor */
	leaq	1(%r8), %rdx
	cmpq	0(%rsp), %rdx
	jge	.Lstencil_no_iplus\@
	movq	%rax, %rdx
	addq	64(%rsp), %rdx
	movsd	(\src,%rdx,8), %xmm1
	subsd	%xmm1, %xmm0
.Lstencil_no_iplus\@:

	/* j-1 neighbor */
	testq	%r9, %r9
	jz	.Lstencil_no_jminus\@
	movq	%rax, %rdx
	subq	16(%rsp), %rdx
	movsd	(\src,%rdx,8), %xmm1
	subsd	%xmm1, %xmm0
.Lstencil_no_jminus\@:

	/* j+1 neighbor */
	leaq	1(%r9), %rdx
	cmpq	8(%rsp), %rdx
	jge	.Lstencil_no_jplus\@
	movq	%rax, %rdx
	addq	16(%rsp), %rdx
	movsd	(\src,%rdx,8), %xmm1
	subsd	%xmm1, %xmm0
.Lstencil_no_jplus\@:

	/* k-1 neighbor */
	testq	%r10, %r10
	jz	.Lstencil_no_kminus\@
	movsd	-8(\src,%rax,8), %xmm1
	subsd	%xmm1, %xmm0
.Lstencil_no_kminus\@:

	/* k+1 neighbor */
	leaq	1(%r10), %rdx
	cmpq	16(%rsp), %rdx
	jge	.Lstencil_no_kplus\@
	movsd	8(\src,%rax,8), %xmm1
	subsd	%xmm1, %xmm0
.Lstencil_no_kplus\@:

	movsd	%xmm0, (%rbp,%rax,8)
	incq	%r10
	jmp	.Lstencil_k\@

.Lstencil_next_j\@:
	incq	%r9
	jmp	.Lstencil_j\@

.Lstencil_next_i\@:
	incq	%r8
	jmp	.Lstencil_i\@

.Lstencil_done\@:
	.endm

	.p2align 4
cg:
	/* The seventh argument, work, is at 8(%rsp) on entry. */
	movq	8(%rsp), %r10

	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$88, %rsp

	movq	%rdi, 0(%rsp)			/* nx */
	movq	%rsi, 8(%rsp)			/* ny */
	movq	%rdx, 16(%rsp)			/* nz */
	movq	%rcx, 24(%rsp)			/* iters */

	movq	%r8, %r12			/* b */
	movq	%r9, %r13			/* x */
	movq	%r10, %r14			/* r = work */

	/* n = nx * ny * nz */
	movq	%rdi, %r15
	imulq	%rsi, %r15
	imulq	%rdx, %r15

	/* p = work + n, q = work + 2*n */
	leaq	(%r14,%r15,8), %rbx
	leaq	(%rbx,%r15,8), %rbp

	/* Plane stride for i neighbors. */
	movq	%rsi, %rax
	imulq	%rdx, %rax
	movq	%rax, 64(%rsp)

	/* q = A*x */
	APPLY_STENCIL %r13

	/*
	 * r = b - q
	 * p = r
	 * rr = r^T*r
	 */
	xorl	%ecx, %ecx
	xorpd	%xmm0, %xmm0
.Linitial_r:
	movsd	(%r12,%rcx,8), %xmm1
	subsd	(%rbp,%rcx,8), %xmm1
	movsd	%xmm1, (%r14,%rcx,8)
	movsd	%xmm1, (%rbx,%rcx,8)
	movsd	%xmm1, %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	incq	%rcx
	cmpq	%r15, %rcx
	jb	.Linitial_r

	movsd	%xmm0, 32(%rsp)
	cmpq	$0, 24(%rsp)
	je	.Lreturn

	.p2align 4
.Literation:
	/* q = A*p */
	APPLY_STENCIL %rbx

	/* denom = p^T*q */
	xorl	%ecx, %ecx
	xorpd	%xmm0, %xmm0
.Ldenominator:
	movsd	(%rbx,%rcx,8), %xmm1
	mulsd	(%rbp,%rcx,8), %xmm1
	addsd	%xmm1, %xmm0
	incq	%rcx
	cmpq	%r15, %rcx
	jb	.Ldenominator

	/* alpha = rr / denom */
	movsd	32(%rsp), %xmm1
	divsd	%xmm0, %xmm1
	movsd	%xmm1, 48(%rsp)

	/*
	 * x += alpha*p
	 * r -= alpha*q
	 * newrr = r^T*r
	 */
	xorl	%ecx, %ecx
	xorpd	%xmm7, %xmm7
	movsd	48(%rsp), %xmm0		/* alpha */
.Lupdate_xr:
	movsd	(%rbx,%rcx,8), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	(%r13,%rcx,8), %xmm1
	movsd	%xmm1, (%r13,%rcx,8)

	movsd	(%rbp,%rcx,8), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	(%r14,%rcx,8), %xmm3
	subsd	%xmm2, %xmm3
	movsd	%xmm3, (%r14,%rcx,8)

	movsd	%xmm3, %xmm4
	mulsd	%xmm3, %xmm4
	addsd	%xmm4, %xmm7

	incq	%rcx
	cmpq	%r15, %rcx
	jb	.Lupdate_xr

	movsd	%xmm7, 40(%rsp)

	/* beta = newrr / rr */
	movsd	%xmm7, %xmm0
	divsd	32(%rsp), %xmm0
	movsd	%xmm0, 56(%rsp)

	/* p = r + beta*p */
	xorl	%ecx, %ecx
.Lupdate_p:
	movsd	(%rbx,%rcx,8), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	(%r14,%rcx,8), %xmm1
	movsd	%xmm1, (%rbx,%rcx,8)
	incq	%rcx
	cmpq	%r15, %rcx
	jb	.Lupdate_p

	/* rr = newrr */
	movq	40(%rsp), %rax
	movq	%rax, 32(%rsp)

	decq	24(%rsp)
	jne	.Literation

.Lreturn:
	movsd	32(%rsp), %xmm0

	addq	$88, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	cg, .-cg

	.section	.rodata
	.p2align 3
.LCsix:
	.double	6.0

	.section	.note.GNU-stack,"",@progbits
