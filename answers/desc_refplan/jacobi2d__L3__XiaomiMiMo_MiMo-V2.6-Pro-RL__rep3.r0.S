/*
 * jacobi2d(tsteps, n, A, B)
 *
 * System V AMD64: tsteps in rdi, n in rsi, A in rdx, B in rcx.
 * Row-major n x n matrices; only interior points (1..n-2, 1..n-2) are written.
 */

	.file	"jacobi2d.S"

	.section	.rodata
	.align	8
.LC0:
	.double	0.2

	.text
	.p2align 4
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	pushq	%rbx
	pushq	%r12

	addq	%rdi, %rdi			/* rdi = 2 * tsteps half-steps */
	vbroadcastsd	.LC0(%rip), %ymm15	/* 0.2 in all 4 lanes */

	testq	%rdi, %rdi
	jle	.Ldone

/* ---- one half-step: dst(i,j) <- 0.2*(src(i,j)+src(i,j-1)+src(i,j+1)+src(i-1,j)+src(i+1,j)) */
.Lhalf:
	leaq	(%rdx,%rsi,8), %r10		/* r10 = src row i     */
	movq	%rdx, %rbx			/* rbx = src row i-1   */
	leaq	(%r10,%rsi,8), %r12		/* r12 = src row i+1   */
	leaq	(%rcx,%rsi,8), %r11		/* r11 = dst row i     */

	movq	%rsi, %r8
	addq	$-2, %r8			/* r8  = number of interior rows */

	.p2align 4
.Lrow:
	/* vector part covers columns 1 .. ((n-2) & -4) */
	movq	%rsi, %rax
	addq	$-2, %rax			/* n-2 */
	andq	$-4, %rax			/* (n-2) & -4 */
	incq	%rax				/* 1 + ((n-2) & -4) */

	movl	$1, %r9d			/* j = 1 */
	cmpq	%rax, %r9
	jge	.Lscalar

	.p2align 4
.Lvector:
	vmovupd	(%r10,%r9,8), %ymm0		/* centre                                  */
	vaddpd	-8(%r10,%r9,8), %ymm0, %ymm0	/* + left   (columns j-1 .. j+2)           */
	vaddpd	8(%r10,%r9,8), %ymm0, %ymm0	/* + right  (columns j+1 .. j+4)           */
	vaddpd	(%rbx,%r9,8), %ymm0, %ymm0	/* + up    (row i-1)                       */
	vaddpd	(%r12,%r9,8), %ymm0, %ymm0	/* + down  (row i+1)                       */
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%r9,8)

	addq	$4, %r9
	cmpq	%rax, %r9
	jl	.Lvector

	/* scalar part covers the remaining columns up to n-2 */
.Lscalar:
	leaq	-1(%rsi), %rax			/* rax = n-1 */
	jmp	.Lscalar_test

	.p2align 4
.Lscalar_body:
	vmovsd	(%r10,%r9,8), %xmm0
	vaddsd	-8(%r10,%r9,8), %xmm0, %xmm0
	vaddsd	8(%r10,%r9,8), %xmm0, %xmm0
	vaddsd	(%rbx,%r9,8), %xmm0, %xmm0
	vaddsd	(%r12,%r9,8), %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%r9,8)
	incq	%r9
.Lscalar_test:
	cmpq	%rax, %r9
	jl	.Lscalar_body

	/* next row: up <- centre, centre <- down, all pointers += 8*n */
.Lrow_next:
	movq	%r10, %rbx
	movq	%r12, %r10
	leaq	(%r12,%rsi,8), %r12
	leaq	(%r11,%rsi,8), %r11
	decq	%r8
	jne	.Lrow

	xchgq	%rdx, %rcx			/* swap source and destination */
	decq	%rdi
	jne	.Lhalf

.Ldone:
	vzeroupper
	popq	%r12
	popq	%rbx
	ret

	.size	jacobi2d, .-jacobi2d
	.section	.note.GNU-stack,"",@progbits
