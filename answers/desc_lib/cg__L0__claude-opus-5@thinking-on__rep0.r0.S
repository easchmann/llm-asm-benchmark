	.text
	.globl	cg
	.type	cg, @function

/* ------------------------------------------------------------------ */
/* frame slots (relative to %rsp inside the body):                     */
/*   0 nx   8 ny   16 nz   24 iters   32 b   40 x                      */
/*  48 r   56 p    64 q    72 n       80 rr  88 it                     */
/*  96 scalar tmp (alpha/beta)                                         */
/* 104 arg0 ptr    112 arg1 ptr                                        */
/* ------------------------------------------------------------------ */

/* v = A*u ; u = [104(%rsp)], v = q = [64(%rsp)] */
.macro	APPLY
	vbroadcastsd	.Lsix(%rip), %ymm0
	movq	0(%rsp), %r12			/* nx          */
	movq	8(%rsp), %r13			/* ny          */
	movq	16(%rsp), %r9			/* nz          */
	movq	%r9, %r15
	shlq	$3, %r15			/* nz*8        */
	movq	%r13, %r14
	imulq	%r9, %r14
	shlq	$3, %r14			/* ny*nz*8     */
	movq	104(%rsp), %rax			/* u row ptr   */
	movq	64(%rsp), %rdi			/* v row ptr   */
	xorl	%r10d, %r10d			/* i = 0       */
.Lai\@:
	/* masks for the i-neighbours (constant over the j loop) */
	movq	$-1, %rbx
	xorl	%ebp, %ebp
	testq	%r10, %r10
	cmovne	%rbx, %rbp
	vmovq	%rbp, %xmm1
	vbroadcastsd	%xmm1, %ymm1		/* mask i-1 */
	xorl	%ebp, %ebp
	leaq	1(%r10), %r11
	cmpq	%r12, %r11
	cmovne	%rbx, %rbp
	vmovq	%rbp, %xmm2
	vbroadcastsd	%xmm2, %ymm2		/* mask i+1 */
	xorl	%r11d, %r11d			/* j = 0    */
.Laj\@:
	movq	$-1, %rbx
	xorl	%ebp, %ebp
	testq	%r11, %r11
	cmovne	%rbx, %rbp
	vmovq	%rbp, %xmm3
	vbroadcastsd	%xmm3, %ymm3		/* mask j-1 */
	xorl	%ebp, %ebp
	leaq	1(%r11), %rcx
	cmpq	%r13, %rcx
	cmovne	%rbx, %rbp
	vmovq	%rbp, %xmm4
	vbroadcastsd	%xmm4, %ymm4		/* mask j+1 */

	/* neighbour row pointers (fall back to the current row) */
	movq	%rax, %rbx
	subq	%r14, %rbx
	testq	%r10, %r10
	cmove	%rax, %rbx			/* i-1 row */
	movq	%rax, %rcx
	addq	%r14, %rcx
	leaq	1(%r10), %rbp
	cmpq	%r12, %rbp
	cmove	%rax, %rcx			/* i+1 row */
	movq	%rax, %rdx
	subq	%r15, %rdx
	testq	%r11, %r11
	cmove	%rax, %rdx			/* j-1 row */
	movq	%rax, %rsi
	addq	%r15, %rsi
	leaq	1(%r11), %rbp
	cmpq	%r13, %rbp
	cmove	%rax, %rsi			/* j+1 row */

	/* ---- k = 0 ---- */
	vmulsd	(%rax), %xmm0, %xmm5
	vmovsd	(%rbx), %xmm6
	vandpd	%xmm1, %xmm6, %xmm6
	vsubsd	%xmm6, %xmm5, %xmm5
	vmovsd	(%rcx), %xmm6
	vandpd	%xmm2, %xmm6, %xmm6
	vsubsd	%xmm6, %xmm5, %xmm5
	vmovsd	(%rdx), %xmm6
	vandpd	%xmm3, %xmm6, %xmm6
	vsubsd	%xmm6, %xmm5, %xmm5
	vmovsd	(%rsi), %xmm6
	vandpd	%xmm4, %xmm6, %xmm6
	vsubsd	%xmm6, %xmm5, %xmm5
	cmpq	$1, %r9
	je	.Lak0\@
	vsubsd	8(%rax), %xmm5, %xmm5
.Lak0\@:
	vmovsd	%xmm5, (%rdi)
	cmpq	$1, %r9
	je	.Larow\@

	/* ---- k = nz-1 ---- */
	movq	%r9, %r8
	decq	%r8
	vmulsd	(%rax,%r8,8), %xmm0, %xmm5
	vmovsd	(%rbx,%r8,8), %xmm6
	vandpd	%xmm1, %xmm6, %xmm6
	vsubsd	%xmm6, %xmm5, %xmm5
	vmovsd	(%rcx,%r8,8), %xmm6
	vandpd	%xmm2, %xmm6, %xmm6
	vsubsd	%xmm6, %xmm5, %xmm5
	vmovsd	(%rdx,%r8,8), %xmm6
	vandpd	%xmm3, %xmm6, %xmm6
	vsubsd	%xmm6, %xmm5, %xmm5
	vmovsd	(%rsi,%r8,8), %xmm6
	vandpd	%xmm4, %xmm6, %xmm6
	vsubsd	%xmm6, %xmm5, %xmm5
	vsubsd	-8(%rax,%r8,8), %xmm5, %xmm5
	vmovsd	%xmm5, (%rdi,%r8,8)

	/* ---- interior k = 1 .. nz-2 ---- */
	movq	%r9, %rbp
	subq	$2, %rbp			/* remaining count */
	jle	.Larow\@
	movl	$1, %r8d
.Lav4\@:
	cmpq	$4, %rbp
	jl	.Lav1\@
	vmulpd	(%rax,%r8,8), %ymm0, %ymm5
	vandpd	(%rbx,%r8,8), %ymm1, %ymm6
	vsubpd	%ymm6, %ymm5, %ymm5
	vandpd	(%rcx,%r8,8), %ymm2, %ymm6
	vsubpd	%ymm6, %ymm5, %ymm5
	vandpd	(%rdx,%r8,8), %ymm3, %ymm6
	vsubpd	%ymm6, %ymm5, %ymm5
	vandpd	(%rsi,%r8,8), %ymm4, %ymm6
	vsubpd	%ymm6, %ymm5, %ymm5
	vsubpd	-8(%rax,%r8,8), %ymm5, %ymm5
	vsubpd	8(%rax,%r8,8), %ymm5, %ymm5
	vmovupd	%ymm5, (%rdi,%r8,8)
	addq	$4, %r8
	subq	$4, %rbp
	jmp	.Lav4\@
.Lav1\@:
	testq	%rbp, %rbp
	jle	.Larow\@
.Lav1l\@:
	vmulsd	(%rax,%r8,8), %xmm0, %xmm5
	vmovsd	(%rbx,%r8,8), %xmm6
	vandpd	%xmm1, %xmm6, %xmm6
	vsubsd	%xmm6, %xmm5, %xmm5
	vmovsd	(%rcx,%r8,8), %xmm6
	vandpd	%xmm2, %xmm6, %xmm6
	vsubsd	%xmm6, %xmm5, %xmm5
	vmovsd	(%rdx,%r8,8), %xmm6
	vandpd	%xmm3, %xmm6, %xmm6
	vsubsd	%xmm6, %xmm5, %xmm5
	vmovsd	(%rsi,%r8,8), %xmm6
	vandpd	%xmm4, %xmm6, %xmm6
	vsubsd	%xmm6, %xmm5, %xmm5
	vsubsd	-8(%rax,%r8,8), %xmm5, %xmm5
	vsubsd	8(%rax,%r8,8), %xmm5, %xmm5
	vmovsd	%xmm5, (%rdi,%r8,8)
	incq	%r8
	decq	%rbp
	jnz	.Lav1l\@
.Larow\@:
	addq	%r15, %rax
	addq	%r15, %rdi
	incq	%r11
	cmpq	%r13, %r11
	jl	.Laj\@
	incq	%r10
	cmpq	%r12, %r10
	jl	.Lai\@
.endm

/* xmm0 = dot(n, [104(%rsp)], [112(%rsp)]) -- strictly sequential */
.macro	DOT
	movq	104(%rsp), %rdi
	movq	112(%rsp), %rsi
	movq	72(%rsp), %rcx
	vxorpd	%xmm0, %xmm0, %xmm0
	xorl	%eax, %eax
.Ldot\@:
	vmovsd	(%rdi,%rax,8), %xmm1
	vmulsd	(%rsi,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rax
	cmpq	%rcx, %rax
	jl	.Ldot\@
.endm

/* ------------------------------------------------------------------ */
cg:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	movq	56(%rsp), %r10			/* work (7th arg) */
	subq	$128, %rsp

	movq	%rdi, 0(%rsp)			/* nx    */
	movq	%rsi, 8(%rsp)			/* ny    */
	movq	%rdx, 16(%rsp)			/* nz    */
	movq	%rcx, 24(%rsp)			/* iters */
	movq	%r8, 32(%rsp)			/* b     */
	movq	%r9, 40(%rsp)			/* x     */

	movq	%rdi, %rax
	imulq	%rsi, %rax
	imulq	%rdx, %rax
	movq	%rax, 72(%rsp)			/* n = nx*ny*nz */
	movq	%r10, 48(%rsp)			/* r = work     */
	leaq	(%r10,%rax,8), %r11
	movq	%r11, 56(%rsp)			/* p = work+n   */
	leaq	(%r11,%rax,8), %r11
	movq	%r11, 64(%rsp)			/* q = work+2n  */

	/* apply(x, q) */
	movq	%r9, 104(%rsp)
	APPLY

	/* r[i] = b[i] - q[i] ; p[i] = r[i] */
	movq	32(%rsp), %r8			/* b */
	movq	48(%rsp), %rdi			/* r */
	movq	56(%rsp), %rsi			/* p */
	movq	64(%rsp), %rdx			/* q */
	movq	72(%rsp), %rcx			/* n */
	xorl	%eax, %eax
.Lres4:
	leaq	4(%rax), %r9
	cmpq	%rcx, %r9
	jg	.Lres1
	vmovupd	(%r8,%rax,8), %ymm1
	vsubpd	(%rdx,%rax,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%rdi,%rax,8)
	vmovupd	%ymm1, (%rsi,%rax,8)
	movq	%r9, %rax
	jmp	.Lres4
.Lres1:
	cmpq	%rcx, %rax
	jge	.Lresd
	vmovsd	(%r8,%rax,8), %xmm1
	vsubsd	(%rdx,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rdi,%rax,8)
	vmovsd	%xmm1, (%rsi,%rax,8)
	incq	%rax
	jmp	.Lres1
.Lresd:

	/* rr = dot(r,r) */
	movq	48(%rsp), %rax
	movq	%rax, 104(%rsp)
	movq	%rax, 112(%rsp)
	DOT
	vmovsd	%xmm0, 80(%rsp)

	movq	$0, 88(%rsp)			/* it = 0 */
.Lit:
	movq	88(%rsp), %rax
	cmpq	24(%rsp), %rax
	jge	.Lfin

	/* apply(p, q) */
	movq	56(%rsp), %rax
	movq	%rax, 104(%rsp)
	APPLY

	/* alpha = rr / dot(p,q) */
	movq	56(%rsp), %rax
	movq	%rax, 104(%rsp)
	movq	64(%rsp), %rax
	movq	%rax, 112(%rsp)
	DOT
	vmovsd	80(%rsp), %xmm1
	vdivsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, 96(%rsp)
	vbroadcastsd	96(%rsp), %ymm7

	/* x += alpha*p ; r -= alpha*q */
	movq	40(%rsp), %rdi			/* x */
	movq	56(%rsp), %rsi			/* p */
	movq	48(%rsp), %rdx			/* r */
	movq	64(%rsp), %r8			/* q */
	movq	72(%rsp), %rcx
	xorl	%eax, %eax
.Lax4:
	leaq	4(%rax), %r9
	cmpq	%rcx, %r9
	jg	.Lax1
	vmulpd	(%rsi,%rax,8), %ymm7, %ymm1
	vaddpd	(%rdi,%rax,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%rdi,%rax,8)
	vmulpd	(%r8,%rax,8), %ymm7, %ymm2
	vmovupd	(%rdx,%rax,8), %ymm3
	vsubpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%rdx,%rax,8)
	movq	%r9, %rax
	jmp	.Lax4
.Lax1:
	cmpq	%rcx, %rax
	jge	.Laxd
	vmulsd	(%rsi,%rax,8), %xmm7, %xmm1
	vaddsd	(%rdi,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rdi,%rax,8)
	vmulsd	(%r8,%rax,8), %xmm7, %xmm2
	vmovsd	(%rdx,%rax,8), %xmm3
	vsubsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%rdx,%rax,8)
	incq	%rax
	jmp	.Lax1
.Laxd:

	/* rr_new = dot(r,r) ; beta = rr_new/rr ; rr = rr_new */
	movq	48(%rsp), %rax
	movq	%rax, 104(%rsp)
	movq	%rax, 112(%rsp)
	DOT
	vmovsd	80(%rsp), %xmm1
	vdivsd	%xmm1, %xmm0, %xmm2
	vmovsd	%xmm0, 80(%rsp)
	vmovsd	%xmm2, 96(%rsp)
	vbroadcastsd	96(%rsp), %ymm7

	/* p = r + beta*p */
	movq	48(%rsp), %rdx			/* r */
	movq	56(%rsp), %rsi			/* p */
	movq	72(%rsp), %rcx
	xorl	%eax, %eax
.Lp4:
	leaq	4(%rax), %r9
	cmpq	%rcx, %r9
	jg	.Lp1
	vmulpd	(%rsi,%rax,8), %ymm7, %ymm1
	vaddpd	(%rdx,%rax,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi,%rax,8)
	movq	%r9, %rax
	jmp	.Lp4
.Lp1:
	cmpq	%rcx, %rax
	jge	.Lpd
	vmulsd	(%rsi,%rax,8), %xmm7, %xmm1
	vaddsd	(%rdx,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi,%rax,8)
	incq	%rax
	jmp	.Lp1
.Lpd:
	incq	88(%rsp)
	jmp	.Lit

.Lfin:
	vmovsd	80(%rsp), %xmm0
	vzeroupper
	addq	$128, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	cg, .-cg

	.section	.rodata
	.align	8
.Lsix:
	.double	6.0

	.section	.note.GNU-stack,"",@progbits
