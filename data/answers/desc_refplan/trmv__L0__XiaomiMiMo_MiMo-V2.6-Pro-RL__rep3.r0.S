/*
 * trmv — y = L * x with L a lower-triangular n x n matrix in row-major order.
 *
 *   void trmv(long n, const double *L, const double *x, double *y);
 *
 * System V:  rdi = n, rsi = L, rdx = x, rcx = y
 *
 * For every row i we only touch columns j = 0 .. i (lower triangle incl. the
 * diagonal), so the garbage above the diagonal is never read.
 *
 * The row is processed in three phases:
 *   1. vector loop, 8 doubles per iteration  (j < (i+1) & ~7)
 *   2. vector loop, 4 doubles per iteration  (j < (i+1) & ~3)
 *   3. scalar loop for the trailing 0..3 entries (j <= i)
 * Every index loaded satisfies j <= i, i.e. everything read is inside the
 * lower triangle and inside the arrays.
 *
 * Only caller-saved registers are used, so no stack frame is created.
 * The accumulation order of the vector partial sums differs from the naive
 * scalar order (4-lane partial sums), which is the usual, accepted rounding
 * difference of a vectorized dot product.
 */

	.file	"trmv.S"
	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	xorl	%r8d, %r8d		/* i = 0                            */
	testq	%rdi, %rdi
	jle	.Ldone			/* n <= 0 -> nothing to do          */

.Lrow:
	vxorpd	%ymm0, %ymm0, %ymm0	/* acc0 = 0 (first  4 partial sums) */
	vxorpd	%ymm2, %ymm2, %ymm2	/* acc1 = 0 (second 4 partial sums) */

	leaq	1(%r8), %r10		/* r10 = i+1 = #entries of the row  */
	movq	%r10, %r11
	andq	$-4, %r11		/* r11 = (i+1) & ~3  vector limit   */
	movq	%r11, %rax
	andq	$-8, %rax		/* rax = (i+1) & ~7  unrolled limit */
	xorl	%r9d, %r9d		/* j = 0                            */

	/* ---- vector part: 8 doubles per iteration --------------------- */
.Lvec8:
	cmpq	%rax, %r9
	jge	.Lvec8done
	vmovupd	(%rsi,%r9,8), %ymm1	/* L[i][j..j+3]                     */
	vmovupd	(%rdx,%r9,8), %ymm4	/* x[j..j+3]                        */
	vmulpd	%ymm4, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	32(%rsi,%r9,8), %ymm1	/* L[i][j+4..j+7]                   */
	vmovupd	32(%rdx,%r9,8), %ymm4	/* x[j+4..j+7]                      */
	vmulpd	%ymm4, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm2
	addq	$8, %r9
	jmp	.Lvec8

	/* ---- vector tail: 4 doubles per iteration --------------------- */
.Lvec8done:
.Lvec4:
	cmpq	%r11, %r9
	jge	.Lvec4done
	vmovupd	(%rsi,%r9,8), %ymm1
	vmovupd	(%rdx,%r9,8), %ymm4
	vmulpd	%ymm4, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r9
	jmp	.Lvec4

	/* ---- horizontal reduction of the 8 partial sums --------------- */
.Lvec4done:
	vaddpd	%ymm2, %ymm0, %ymm0	/* 8 lanes -> 4 lanes               */
	vextractf128 $1, %ymm0, %xmm3	/* xmm3 = [a2,a3]                   */
	vaddpd	%xmm0, %xmm3, %xmm3	/* xmm3 = [a0+a2, a1+a3]            */
	vhaddpd	%xmm3, %xmm3, %xmm3	/* xmm3[0] = total of all lanes     */

	/* ---- scalar tail: remaining entries j = (i+1)&~3 .. i ---------- */
.Lscalar:
	cmpq	%r10, %r9
	jge	.Lscaldone
	vmovsd	(%rsi,%r9,8), %xmm4	/* L[i][j]                          */
	vmovsd	(%rdx,%r9,8), %xmm5	/* x[j]                             */
	vmulsd	%xmm5, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	incq	%r9
	jmp	.Lscalar

	/* ---- store y[i], advance to the next row ---------------------- */
.Lscaldone:
	vmovsd	%xmm3, (%rcx,%r8,8)	/* y[i] = sum                       */
	leaq	(%rsi,%rdi,8), %rsi	/* next row: stride 8*n bytes       */
	incq	%r8
	cmpq	%rdi, %r8
	jl	.Lrow

.Ldone:
	vzeroupper
	ret
	.size	trmv, .-trmv

	.section	.note.GNU-stack,"",@progbits
