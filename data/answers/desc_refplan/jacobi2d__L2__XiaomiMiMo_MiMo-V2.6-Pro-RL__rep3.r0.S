/*
 * void jacobi2d(long tsteps, long n, double *A, double *B);
 *
 * x86-64, System V ABI, GNU assembler (AT&T syntax).
 *
 * The step "B = f(A); A = g(B)" is implemented as two half-steps
 *   dest[i][j] = 0.2 * (src[i][j] + src[i][j-1] + src[i][j+1]
 *                       + src[i+1][j] + src[i-1][j])
 * with src/dest alternating between (A,B) and (B,A), so
 * 2 * tsteps half-steps are run in total.
 *
 * Registers:
 *   rdi  remaining half-steps (2 * tsteps)
 *   rsi  n
 *   rdx  source matrix base
 *   rcx  destination matrix base
 *   r13  n - 1            (row limit and scalar column limit)
 *   rax  1 + ((n-2) & -4) (end of the vector part)
 *   r8   row index i
 *   r9   column index j
 *   r10  source row i
 *   rbx  source row i-1
 *   r12  source row i+1
 *   r11  destination row i
 *   ymm15  0.2 broadcast
 */

	.text
	.globl	jacobi2d
	.type	jacobi2d, @function

jacobi2d:
	pushq	%rbx
	pushq	%r12
	pushq	%r13

	leaq	(%rdi,%rdi), %rdi		/* rdi = 2 * tsteps half-steps */
	leaq	-1(%rsi), %r13			/* r13 = n - 1 */
	leaq	-2(%rsi), %rax			/* rax = n - 2 */
	andq	$-4, %rax			/* rax = (n - 2) & -4 */
	incq	%rax				/* rax = 1 + ((n - 2) & -4) */

	vbroadcastsd	.LC0(%rip), %ymm15	/* 0.2 in all four lanes */

	.p2align	4
.Lhalf_step:
	/* row pointers for this half-step */
	leaq	(%rdx,%rsi,8), %r10		/* source row i (i = 1) */
	leaq	(%r10,%rsi,8), %r12		/* source row i+1 (i = 2) */
	movq	%rdx, %rbx			/* source row i-1 (i = 0) */
	leaq	(%rcx,%rsi,8), %r11		/* destination row i (i = 1) */
	movl	$1, %r8d			/* i = 1 */

	.p2align	4
.Lrow:
	movl	$1, %r9d			/* j = 1 */

	.p2align	4
.Lvec:
	cmpq	%rax, %r9
	jge	.Lvec_done

	vmovupd	(%r10,%r9,8), %ymm0		/* centre  A[i][j]     */
	vmovupd	-8(%r10,%r9,8), %ymm1		/* left    A[i][j-1]   */
	vmovupd	8(%r10,%r9,8), %ymm2		/* right   A[i][j+1]   */
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	(%r12,%r9,8), %ymm1		/* A[i+1][j]           */
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%rbx,%r9,8), %ymm1		/* A[i-1][j]           */
	vaddpd	%ymm1, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%r9,8)

	addq	$4, %r9
	jmp	.Lvec

	.p2align	4
.Lvec_done:
	.p2align	4
.Lscalar:
	cmpq	%r13, %r9
	jge	.Lscalar_done

	vmovsd	(%r10,%r9,8), %xmm0		/* centre  A[i][j]     */
	vmovsd	-8(%r10,%r9,8), %xmm1		/* left    A[i][j-1]   */
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	8(%r10,%r9,8), %xmm1		/* right   A[i][j+1]   */
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%r12,%r9,8), %xmm1		/* A[i+1][j]           */
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%rbx,%r9,8), %xmm1		/* A[i-1][j]           */
	vaddsd	%xmm1, %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%r9,8)

	incq	%r9
	jmp	.Lscalar

.Lscalar_done:
	/* next row */
	leaq	(%rbx,%rsi,8), %rbx
	leaq	(%r10,%rsi,8), %r10
	leaq	(%r12,%rsi,8), %r12
	leaq	(%r11,%rsi,8), %r11
	incq	%r8
	cmpq	%r13, %r8			/* i < n - 1 ? */
	jl	.Lrow

	/* next half-step: swap source and destination */
	xchg	%rdx, %rcx
	subq	$1, %rdi
	jnz	.Lhalf_step

	vzeroupper
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	jacobi2d, .-jacobi2d

	.section	.rodata
	.p2align	3
.LC0:
	.quad	0x3fc999999999999a		/* double 0.2 */

	.section	.note.GNU-stack,"",@progbits
