	.text
	.p2align 4
	.globl	cg
	.type	cg, @function

/*
 * Apply the grid operator.
 *
 * Input:
 *   rdi = u
 *   rsi = v
 *   r12 = nx, r13 = ny, r14 = nz, r15 = nx*ny*nz
 *
 * Clobbers only caller-saved integer registers and xmm0/xmm1.
 */
.macro APPLY
	movq	%r13, %r9
	imulq	%r14, %r9		/* r9 = ny*nz (plane size) */
	movq	%r12, %r11
	decq	%r11			/* r11 = nx-1 */
	xorl	%r10d, %r10d		/* i */
	xorl	%r8d, %r8d		/* linear element index c */

.Lapply_i\@:
	xorl	%ecx, %ecx		/* j */
.Lapply_j\@:
	xorl	%edx, %edx		/* k */
.Lapply_k\@:
	movsd	(%rdi,%r8,8), %xmm0
	mulsd	.LCsix(%rip), %xmm0

	/* i > 0: subtract u[c-ny*nz]. */
	testq	%r10, %r10
	jz	.Lapply_skip_im\@
	movq	%r8, %rax
	subq	%r9, %rax
	movsd	(%rdi,%rax,8), %xmm1
	subsd	%xmm1, %xmm0
.Lapply_skip_im\@:

	/* i < nx-1: subtract u[c+ny*nz]. */
	cmpq	%r11, %r10
	je	.Lapply_skip_ip\@
	movq	%r8, %rax
	addq	%r9, %rax
	movsd	(%rdi,%rax,8), %xmm1
	subsd	%xmm1, %xmm0
.Lapply_skip_ip\@:

	/* j > 0: subtract u[c-nz]. */
	testq	%rcx, %rcx
	jz	.Lapply_skip_jm\@
	movq	%r8, %rax
	subq	%r14, %rax
	movsd	(%rdi,%rax,8), %xmm1
	subsd	%xmm1, %xmm0
.Lapply_skip_jm\@:

	/* j < ny-1: subtract u[c+nz]. */
	leaq	1(%rcx), %rax
	cmpq	%r13, %rax
	je	.Lapply_skip_jp\@
	movq	%r8, %rax
	addq	%r14, %rax
	movsd	(%rdi,%rax,8), %xmm1
	subsd	%xmm1, %xmm0
.Lapply_skip_jp\@:

	/* k > 0: subtract u[c-1]. */
	testq	%rdx, %rdx
	jz	.Lapply_skip_km\@
	leaq	-1(%r8), %rax
	movsd	(%rdi,%rax,8), %xmm1
	subsd	%xmm1, %xmm0
.Lapply_skip_km\@:

	/* k < nz-1: subtract u[c+1]. */
	leaq	1(%rdx), %rax
	cmpq	%r14, %rax
	je	.Lapply_skip_kp\@
	leaq	1(%r8), %rax
	movsd	(%rdi,%rax,8), %xmm1
	subsd	%xmm1, %xmm0
.Lapply_skip_kp\@:

	movsd	%xmm0, (%rsi,%r8,8)
	incq	%r8
	incq	%rdx
	cmpq	%r14, %rdx
	jb	.Lapply_k\@

	incq	%rcx
	cmpq	%r13, %rcx
	jb	.Lapply_j\@

	incq	%r10
	cmpq	%r12, %r10
	jb	.Lapply_i\@
.endm

cg:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$64, %rsp

	/* Local stack slots:
	 *   0: r       8: p      16: q
	 *  24: rr     32: alpha/beta
	 *  40: b      48: rr_new
	 */
	movq	%rdi, %r12		/* nx */
	movq	%rsi, %r13		/* ny */
	movq	%rdx, %r14		/* nz */
	movq	%rcx, %rbx		/* remaining iterations */
	movq	%r9, %rbp		/* x */
	movq	%r8, 40(%rsp)		/* b */

	movq	%r13, %r15
	imulq	%r14, %r15
	imulq	%r12, %r15		/* n = nx*ny*nz */

	movq	120(%rsp), %rax		/* work, the seventh argument */
	movq	%rax, 0(%rsp)		/* r = work */
	leaq	(%rax,%r15,8), %rdx
	movq	%rdx, 8(%rsp)		/* p = work+n */
	leaq	(%rdx,%r15,8), %rdx
	movq	%rdx, 16(%rsp)		/* q = work+2*n */

	/* q = A*x */
	movq	%rbp, %rdi
	movq	16(%rsp), %rsi
	APPLY

	/* r = b-q; p = r */
	movq	0(%rsp), %rsi
	movq	8(%rsp), %rdi
	movq	16(%rsp), %rdx
	movq	40(%rsp), %rax
	xorl	%ecx, %ecx
.Linit_rp:
	movsd	(%rax,%rcx,8), %xmm0
	subsd	(%rdx,%rcx,8), %xmm0
	movsd	%xmm0, (%rsi,%rcx,8)
	movsd	%xmm0, (%rdi,%rcx,8)
	incq	%rcx
	cmpq	%r15, %rcx
	jb	.Linit_rp

	/* rr = dot(n,r,r), retaining the specified scalar summation order. */
	movq	0(%rsp), %rsi
	xorpd	%xmm0, %xmm0
	xorl	%ecx, %ecx
.Linitial_rr:
	movsd	(%rsi,%rcx,8), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	incq	%rcx
	cmpq	%r15, %rcx
	jb	.Linitial_rr
	movsd	%xmm0, 24(%rsp)

	testq	%rbx, %rbx
	jz	.Ldone

.Literation:
	/* q = A*p */
	movq	8(%rsp), %rdi
	movq	16(%rsp), %rsi
	APPLY

	/* denominator = dot(n,p,q) */
	movq	8(%rsp), %rsi
	movq	16(%rsp), %rdx
	xorpd	%xmm0, %xmm0
	xorl	%ecx, %ecx
.Ldot_pq:
	movsd	(%rsi,%rcx,8), %xmm1
	mulsd	(%rdx,%rcx,8), %xmm1
	addsd	%xmm1, %xmm0
	incq	%rcx
	cmpq	%r15, %rcx
	jb	.Ldot_pq

	/* alpha = rr/denominator */
	movsd	24(%rsp), %xmm1
	divsd	%xmm0, %xmm1
	movsd	%xmm1, 32(%rsp)

	/* x += alpha*p; r -= alpha*q */
	movq	0(%rsp), %rsi
	movq	8(%rsp), %rdi
	movq	16(%rsp), %rdx
	movsd	32(%rsp), %xmm2
	xorl	%ecx, %ecx
.Lupdate_xr:
	movsd	(%rbp,%rcx,8), %xmm0
	movsd	(%rdi,%rcx,8), %xmm1
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, (%rbp,%rcx,8)

	movsd	(%rsi,%rcx,8), %xmm0
	movsd	(%rdx,%rcx,8), %xmm1
	mulsd	%xmm2, %xmm1
	subsd	%xmm1, %xmm0
	movsd	%xmm0, (%rsi,%rcx,8)

	incq	%rcx
	cmpq	%r15, %rcx
	jb	.Lupdate_xr

	/* rr_new = dot(n,r,r) */
	movq	0(%rsp), %rsi
	xorpd	%xmm0, %xmm0
	xorl	%ecx, %ecx
.Ldot_rr_new:
	movsd	(%rsi,%rcx,8), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	incq	%rcx
	cmpq	%r15, %rcx
	jb	.Ldot_rr_new

	/* beta = rr_new/rr, then install rr_new as rr. */
	movsd	%xmm0, 48(%rsp)
	movsd	24(%rsp), %xmm1
	divsd	%xmm1, %xmm0
	movsd	%xmm0, 32(%rsp)
	movsd	48(%rsp), %xmm0
	movsd	%xmm0, 24(%rsp)

	/* p = r + beta*p */
	movq	0(%rsp), %rsi
	movq	8(%rsp), %rdi
	movsd	32(%rsp), %xmm2
	xorl	%ecx, %ecx
.Lupdate_p:
	movsd	(%rsi,%rcx,8), %xmm0
	movsd	(%rdi,%rcx,8), %xmm1
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, (%rdi,%rcx,8)
	incq	%rcx
	cmpq	%r15, %rcx
	jb	.Lupdate_p

	decq	%rbx
	jnz	.Literation

.Ldone:
	movsd	24(%rsp), %xmm0
	addq	$64, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	cg, .-cg

	.section .rodata
	.p2align 3
.LCsix:
	.double	6.0

	.section .note.GNU-stack,"",@progbits
