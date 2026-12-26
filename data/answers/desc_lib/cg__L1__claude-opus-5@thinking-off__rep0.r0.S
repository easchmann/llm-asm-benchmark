	.text
	.globl	cg
	.type	cg, @function

/* ---- stack frame layout (relative to %rbp) ----
   -48  nx        -56  ny        -64  nz        -72  n
   -80  iters     -88  b         -96  x         -104 r
   -112 p         -120 q         -128 rr(double)
   -136 strideI   -144 strideJ   -152 u-row ptr -160 out-row ptr
*/
cg:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$136, %rsp

	movq	%rdi, -48(%rbp)		/* nx */
	movq	%rsi, -56(%rbp)		/* ny */
	movq	%rdx, -64(%rbp)		/* nz */
	movq	%rcx, -80(%rbp)		/* iters */
	movq	%r8,  -88(%rbp)		/* b */
	movq	%r9,  -96(%rbp)		/* x */
	movq	16(%rbp), %rax		/* work */
	movq	%rax, -104(%rbp)	/* r = work */

	movq	-48(%rbp), %rax
	imulq	-56(%rbp), %rax
	imulq	-64(%rbp), %rax
	movq	%rax, -72(%rbp)		/* n */

	movq	-56(%rbp), %rbx
	imulq	-64(%rbp), %rbx
	shlq	$3, %rbx
	movq	%rbx, -136(%rbp)	/* strideI bytes */
	movq	-64(%rbp), %rbx
	shlq	$3, %rbx
	movq	%rbx, -144(%rbp)	/* strideJ bytes */

	leaq	0(,%rax,8), %rdx
	movq	-104(%rbp), %rcx
	addq	%rdx, %rcx
	movq	%rcx, -112(%rbp)	/* p = work + n */
	addq	%rdx, %rcx
	movq	%rcx, -120(%rbp)	/* q = work + 2n */
...
