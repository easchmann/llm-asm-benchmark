/*
 *  void mvt(long n, double *x1, double *x2,
 *           const double *y_1, const double *y_2, const double *A);
 *
 *   x1 += A * y_1
 *   x2 += A^T * y_2
 *
 *   A is n x n row-major.  One fused pass over the rows of A:
 *
 *     for every row i:
 *       x1[i] += sum_j A[i][j] * y_1[j]          (dot product of row i with y_1)
 *       x2[j] += A[i][j] * y_2[i]   for each j   (row i scaled by y_2[i])
 *
 *   Summing the second identity over i yields exactly x2 += A^T y_2.
 *   Every array is touched with unit stride, and A is read exactly once.
 *
 *   GNU assembler, AT&T syntax, x86-64, System V ABI.  SSE2/AVX/AVX2 only.
 */

	.file	"mvt.S"

	.text
	.globl	mvt
	.type	mvt, @function
	.p2align 4
mvt:
	/* Arguments (System V AMD64):
	 *   %rdi = n        (unchanged for the whole function)
	 *   %rsi = x1       (cursor: points at x1[i] at the start of row i)
	 *   %rdx = x2       (fixed base pointer)
	 *   %rcx = y_1      (fixed base pointer)
	 *   %r8  = y_2      (cursor: points at y_2[i] at the start of row i)
	 *   %r9  = A        (cursor: points at A[i][0] at the start of row i)
	 * Only %rbp is callee-saved and it is saved/restored here.
	 */
	pushq	%rbp
	movq	%rdi, %rbp
	salq	$3, %rbp		/* %rbp = rowStride = 8*n bytes      */
	movq	%rdi, %r11		/* %r11 = remaining rows = n (>= 1)  */

	/*
	 * ---------------- Row loop ----------------
	 */
	.p2align 4
.Lrow:
	vbroadcastsd	(%r8), %ymm6		/* ymm6 = y_2[i] in all 4 lanes   */
	vxorpd		%ymm2, %ymm2, %ymm2	/* dot accumulators (independent  */
	vxorpd		%ymm3, %ymm3, %ymm3	/* chains to hide add latency)    */

	xorq		%r10, %r10		/* byte offset inside the row     */
	movq		%rdi, %rax
	shrq		$3, %rax		/* count8 = n >> 3                 */
	jz		.Lblock4		/* no 8-element block             */

	/*
	 * ------ Stage (a): 8 columns per iteration ------
	 */
	.p2align 4
.Lblock8:
	vmovupd		(%r9,%r10), %ymm0	/* A  [i][j .. j+3]   */
	vmovupd		32(%r9,%r10), %ymm1	/* A  [i][j+4.. j+7]  */
	vmovupd		(%rcx,%r10), %ymm4	/* y_1[j .. j+3]      */
	vmovupd		32(%rcx,%r10), %ymm5	/* y_1[j+4.. j+7]     */

	vmulpd		%ymm4, %ymm0, %ymm4
	vaddpd		%ymm4, %ymm2, %ymm2
	vmulpd		%ymm5, %ymm1, %ymm5
	vaddpd		%ymm5, %ymm3, %ymm3

	/* x2[j .. j+3] += A[i][j..j+3] * y_2[i] */
	vmovupd		(%rdx,%r10), %ymm7
	vmulpd		%ymm6, %ymm0, %ymm9
	vaddpd		%ymm9, %ymm7, %ymm7
	vmovupd		%ymm7, (%rdx,%r10)

	/* x2[j+4.. j+7] += A[i][j+4..j+7] * y_2[i] */
	vmovupd		32(%rdx,%r10), %ymm8
	vmulpd		%ymm6, %ymm1, %ymm10
	vaddpd		%ymm10, %ymm8, %ymm8
	vmovupd		%ymm8, 32(%rdx,%r10)

	addq		$64, %r10
	decq		%rax
	jnz		.Lblock8

	/*
	 * ------ Stage (b): exactly 4 columns, only if (n & 4) ------
	 */
.Lblock4:
	testq		$4, %rdi
	jz		.Lreduce

	vmovupd		(%r9,%r10), %ymm0	/* A  [i][j .. j+3]   */
	vmovupd		(%rcx,%r10), %ymm4	/* y_1[j .. j+3]      */
	vmulpd		%ymm4, %ymm0, %ymm4
	vaddpd		%ymm4, %ymm2, %ymm2

	vmovupd		(%rdx,%r10), %ymm7	/* x2[j .. j+3]      */
	vmulpd		%ymm6, %ymm0, %ymm9
	vaddpd		%ymm9, %ymm7, %ymm7
	vmovupd		%ymm7, (%rdx,%r10)

	addq		$32, %r10

	/*
	 * ------ Horizontal reduction of the two dot accumulators ------
	 */
.Lreduce:
	vaddpd		%ymm3, %ymm2, %ymm0	/* sum of the two chains   */
	vextractf128	$1, %ymm0, %xmm1	/* high 128-bit lane       */
	vaddpd		%xmm1, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm1	/* swap the two doubles    */
	vaddpd		%xmm1, %xmm0, %xmm0	/* xmm0[0] = full dot so far */

	/*
	 * ------ Stage (c): scalar tail of (n & 3) columns ------
	 */
	movq		%rdi, %rax
	andq		$3, %rax
	jz		.Lrowend

	.p2align 4
.Lscalar:
	vmovsd		(%r9,%r10), %xmm1	/* A[i][j]   */
	vmovsd		(%rcx,%r10), %xmm2	/* y_1[j]    */
	vmulsd		%xmm2, %xmm1, %xmm2
	vaddsd		%xmm2, %xmm0, %xmm0	/* dot += A[i][j]*y_1[j] */

	vmovsd		(%r8), %xmm4		/* y_2[i] (unchanged this row) */
	vmovsd		(%rdx,%r10), %xmm3	/* x2[j]                        */
	vmulsd		%xmm4, %xmm1, %xmm1
	vaddsd		%xmm1, %xmm3, %xmm3
	vmovsd		%xmm3, (%rdx,%r10)

	addq		$8, %r10
	decq		%rax
	jnz		.Lscalar

	/*
	 * ------ Finish row i and advance the cursors ------
	 */
.Lrowend:
	vaddsd		(%rsi), %xmm0, %xmm0	/* x1[i] += dot          */
	vmovsd		%xmm0, (%rsi)

	addq		$8, %rsi		/* -> x1[i+1]            */
	addq		$8, %r8			/* -> y_2[i+1]           */
	addq		%rbp, %r9		/* -> A[i+1][0]          */
	decq		%r11
	jnz		.Lrow

	popq		%rbp
	ret

	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits
