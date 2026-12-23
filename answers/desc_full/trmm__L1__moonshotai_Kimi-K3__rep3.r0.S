	.file	"trmm.S"
	.text
	.globl	trmm
	.type	trmm, @function
/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * System V ABI:
 *   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 *
 * Computes, for each row i (in increasing order) and each column j:
 *   B[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
 *
 * Implementation notes:
 *   - For each row i we walk column i of A (elements A[k][i], k > i) with
 *     the row stride m, while walking the corresponding rows of B.
 *   - The accumulator for B[i][j..] lives in registers across the whole
 *     k loop, so each row of B is read once and written once per i.
 *   - Columns are processed in blocks of 8 (two YMM registers), then 4,
 *     then scalars, so any n >= 1 works.
 *   - Only SSE2/AVX instructions are used (no FMA, no AVX-512).
 */
trmm:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* ymm8 = alpha broadcast to all four lanes */
	vmovapd	%xmm0, %xmm8
	vunpcklpd %xmm8, %xmm8, %xmm8		/* xmm8 = [alpha, alpha] */
	vinsertf128 $1, %xmm8, %ymm8, %ymm8	/* ymm8 = [alpha]*4       */

	movq	%rsi, %rbx
	andq	$-4, %rbx			/* rbx = n & ~3 : 4-wide limit  */
	movq	%rsi, %r15
	andq	$-8, %r15			/* r15 = n & ~7 : 8-wide limit  */

	leaq	(%rdx,%rdi,8), %r13		/* r13 = &A[(i+1)*m + i], i = 0 */
	leaq	(%rcx,%rsi,8), %r14		/* r14 = &B[(i+1)*n],   i = 0 */
	movq	%rcx, %r10			/* r10 = &B[i*n],         i = 0 */
	xorl	%r8d, %r8d			/* r8  = i = 0                */

.Lrow:
	cmpq	%rdi, %r8
	jge	.Lret

	/* r12 = &A[m*m + i], the end pointer for the walk down column i */
	movq	%rdi, %r12
	imulq	%rdi, %r12
	addq	%r8, %r12
	leaq	(%rdx,%r12,8), %r12

	xorl	%r9d, %r9d			/* r9 = j = 0 */

	/* ---------------- 8-column blocks ---------------- */
.Lj8:
	cmpq	%r15, %r9
	jae	.Lj4test
	vmovupd	(%r10,%r9,8), %ymm9		/* acc0 = B[i][j   .. j+3] */
	vmovupd	32(%r10,%r9,8), %ymm12		/* acc1 = B[i][j+4 .. j+7] */
	movq	%r13, %r11			/* r11 = &A[k*m+i], k = i+1  */
	leaq	(%r14,%r9,8), %rax		/* rax = &B[k*n+j], k = i+1  */
.Lk8:
	cmpq	%r12, %r11
	jae	.Lk8done
	vbroadcastsd (%r11), %ymm10		/* A[k][i] in all lanes */
	vmulpd	(%rax), %ymm10, %ymm11
	vaddpd	%ymm11, %ymm9, %ymm9
	vmulpd	32(%rax), %ymm10, %ymm11
	vaddpd	%ymm11, %ymm12, %ymm12
	leaq	(%r11,%rdi,8), %r11		/* next row of A */
	leaq	(%rax,%rsi,8), %rax		/* next row of B */
	jmp	.Lk8
.Lk8done:
	vmulpd	%ymm8, %ymm9, %ymm9		/* alpha * acc0 */
	vmovupd	%ymm9, (%r10,%r9,8)
	vmulpd	%ymm8, %ymm12, %ymm12		/* alpha * acc1 */
	vmovupd	%ymm12, 32(%r10,%r9,8)
	addq	$8, %r9
	jmp	.Lj8

	/* ---------------- 4-column blocks ---------------- */
.Lj4test:
	cmpq	%rbx, %r9
	jae	.Lj1test
.Lj4:
	vmovupd	(%r10,%r9,8), %ymm9		/* acc = B[i][j..j+3] */
	movq	%r13, %r11
	leaq	(%r14,%r9,8), %rax
.Lk4:
	cmpq	%r12, %r11
	jae	.Lk4done
	vbroadcastsd (%r11), %ymm10
	vmulpd	(%rax), %ymm10, %ymm11
	vaddpd	%ymm11, %ymm9, %ymm9
	leaq	(%r11,%rdi,8), %r11
	leaq	(%rax,%rsi,8), %rax
	jmp	.Lk4
.Lk4done:
	vmulpd	%ymm8, %ymm9, %ymm9
	vmovupd	%ymm9, (%r10,%r9,8)
	addq	$4, %r9
	cmpq	%rbx, %r9
	jb	.Lj4

	/* ---------------- scalar tail ---------------- */
.Lj1test:
	cmpq	%rsi, %r9
	jae	.Lnextrow
.Lj1:
	vmovsd	(%r10,%r9,8), %xmm9		/* acc = B[i][j] */
	movq	%r13, %r11
	leaq	(%r14,%r9,8), %rax
.Lk1:
	cmpq	%r12, %r11
	jae	.Lk1done
	vmovsd	(%r11), %xmm10			/* A[k][i] */
	vmulsd	(%rax), %xmm10, %xmm11		/* A[k][i] * B[k][j] */
	vaddsd	%xmm11, %xmm9, %xmm9
	leaq	(%r11,%rdi,8), %r11
	leaq	(%rax,%rsi,8), %rax
	jmp	.Lk1
.Lk1done:
	vmulsd	%xmm8, %xmm9, %xmm9		/* alpha * acc */
	vmovsd	%xmm9, (%r10,%r9,8)
	addq	$1, %r9
	cmpq	%rsi, %r9
	jb	.Lj1

.Lnextrow:
	addq	$1, %r8
	leaq	(%r13,%rdi,8), %r13		/* r13 += m*8        */
	addq	$8, %r13			/*      => (m+1)*8   */
	leaq	(%r14,%rsi,8), %r14		/* r14 += n*8        */
	leaq	(%r10,%rsi,8), %r10		/* r10 += n*8        */
	jmp	.Lrow

.Lret:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	trmm, .-trmm
	.section .note.GNU-stack,"",@progbits
