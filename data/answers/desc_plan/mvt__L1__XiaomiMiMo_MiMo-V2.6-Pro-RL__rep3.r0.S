/*
 * mvt -- two matrix-vector products of a row-major n x n matrix.
 *
 *   void mvt(long n, double *x1, double *x2,
 *            const double *y_1, const double *y_2, const double *A)
 *   {
 *       for (long i = 0; i < n; i++)                 / row pass    /
 *           x1[i] += sum_j A[i*n + j] * y_1[j];
 *       for (long i = 0; i < n; i++)                 / column pass /
 *           x2[i] += sum_j A[j*n + i] * y_2[j];
 *   }
 *
 * System V AMD64 ABI:  %rdi = n, %rsi = x1, %rdx = x2,
 *                      %rcx = y_1, %r8 = y_2, %r9 = A.
 *
 * Register assignment in the body:
 *   %rbx = n                          (callee saved)
 *   %r12 = A  base                    (callee saved)
 *   %r13 = 8*n = row stride of A      (callee saved)
 *   %r14 = x2 base                    (callee saved)
 *   %r15 = y_2 base                   (callee saved)
 *
 * Bulk work uses packed AVX doubles (4 per 256-bit vector); the
 * residuals (1..3 elements per row in the row pass, 1..7 columns in the
 * column pass) are handled with scalar SSE2 operations.  No FMA, no
 * AVX-512, no calls into other functions.  Every memory operand is an
 * unaligned form (vmovupd / vmovsd / scalar loads), so the arrays need
 * only the alignment guaranteed by C.
 *
 * The row pass turns the row A[i][*] into a dot product with y_1, so it
 * is straightforwardly vectorised over j.  The column pass exploits the
 * fact that 4 consecutive columns are contiguous in a row-major row: a
 * block of 8 columns is accumulated with two 4-lane accumulator vectors,
 * one pair of vector loads per row, and a broadcast of y_2[j].
 */

	.text
	.globl	mvt
	.type	mvt, @function
	.align	16
mvt:
	/* ---- prologue: 5 callee-saved registers ----------------------- */
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbx		/* %rbx = n                */
	movq	%r9, %r12		/* %r12 = A base           */
	movq	%rbx, %r13
	salq	$3, %r13		/* %r13 = 8*n (row stride) */
	movq	%rdx, %r14		/* %r14 = x2 base          */
	movq	%r8, %r15		/* %r15 = y_2 base         */

	/*******************************************************************
	 * PASS A -- row pass:  x1[i] += dot(A[i][*], y_1)
	 *
	 *   %rax = pointer to the first element of the current row of A
	 *   %rsi = &x1[i]
	 *   %rcx = base of y_1 (constant through the pass)
	 *   %r11 = row index i
	 ******************************************************************/
	movq	%r12, %rax
	xorl	%r11d, %r11d

.Lmvt_row:
	movq	%rax, %r10		/* %r10 = A working pointer    */
	movq	%rcx, %rdi		/* %rdi = y_1 working pointer  */
	movq	%rbx, %rdx		/* %rdx = elements left in row */

	/* accumulators:  ymm0..ymm3  16-element groups
	 *                ymm4        4-element groups
	 *                xmm9        scalar tail                       */
	vxorpd	%xmm9, %xmm9, %xmm9
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm4, %ymm4, %ymm4

	/* ---- (a) groups of 16 elements ----------------------------- */
	cmpq	$16, %rdx
	jb	.Lmvt_a4
.Lmvt_a16:
	vmovupd	(%r10), %ymm5
	vmovupd	(%rdi), %ymm6
	vmulpd	%ymm6, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0

	vmovupd	32(%r10), %ymm5
	vmovupd	32(%rdi), %ymm6
	vmulpd	%ymm6, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1

	vmovupd	64(%r10), %ymm5
	vmovupd	64(%rdi), %ymm6
	vmulpd	%ymm6, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	vmovupd	96(%r10), %ymm5
	vmovupd	96(%rdi), %ymm6
	vmulpd	%ymm6, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3

	addq	$128, %r10
	addq	$128, %rdi
	subq	$16, %rdx
	cmpq	$16, %rdx
	jae	.Lmvt_a16

	/* ---- (b) groups of 4 elements ------------------------------ */
.Lmvt_a4:
	cmpq	$4, %rdx
	jb	.Lmvt_ascalar
.Lmvt_a4_loop:
	vmovupd	(%r10), %ymm5
	vmovupd	(%rdi), %ymm6
	vmulpd	%ymm6, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	addq	$32, %r10
	addq	$32, %rdi
	subq	$4, %rdx
	cmpq	$4, %rdx
	jae	.Lmvt_a4_loop

	/* ---- (c) scalar tail (0..3 elements) ----------------------- */
.Lmvt_ascalar:
	testq	%rdx, %rdx
	jz	.Lmvt_areduce
.Lmvt_ascalar_loop:
	vmovsd	(%r10), %xmm5
	vmulsd	(%rdi), %xmm5, %xmm5
	vaddsd	%xmm5, %xmm9, %xmm9
	addq	$8, %r10
	addq	$8, %rdi
	decq	%rdx
	jnz	.Lmvt_ascalar_loop

	/* ---- horizontal reduction and store ------------------------ */
.Lmvt_areduce:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm4, %ymm0, %ymm0
	vhaddpd	%ymm0, %ymm0, %ymm0	/* [s0+s1,s0+s1,s2+s3,s2+s3]  */
	vextractf128 $1, %ymm0, %xmm10	/* xmm10 = [s2+s3,...]        */
	vaddsd	%xmm10, %xmm0, %xmm0	/* s0+s1+s2+s3                */
	vaddsd	%xmm9, %xmm0, %xmm0	/* plus scalar tail           */
	vaddsd	(%rsi), %xmm0, %xmm0	/* add the previous x1[i]     */
	vmovsd	%xmm0, (%rsi)

	addq	$8, %rsi		/* next x1 entry              */
	addq	%r13, %rax		/* next row of A              */
	incq	%r11
	cmpq	%rbx, %r11
	jb	.Lmvt_row

	/*******************************************************************
	 * PASS B -- column pass:  x2[i] += sum_j A[j*n+i] * y_2[j]
	 *
	 * Blocks of 8 columns are accumulated with two 4-lane vectors,
	 * then one 4-column block if the remainder is >= 4, then the
	 * remaining 0..3 columns scalar.
	 *
	 *   %r9  := byte offset of the current column block inside a row
	 ******************************************************************/

	/* ---- (a) 8-column blocks ----------------------------------- */
	movq	%rbx, %r8
	shrq	$3, %r8			/* %r8 = number of 8-blocks   */
	xorl	%r9d, %r9d		/* column byte offset = 0     */
	testq	%r8, %r8
	jz	.Lmvt_b_rem

.Lmvt_b8:
	leaq	(%r12, %r9), %rdi	/* A + offset of block        */
	movq	%r15, %rcx		/* y_2 pointer                */
	vxorpd	%ymm0, %ymm0, %ymm0	/* columns i..i+3             */
	vxorpd	%ymm1, %ymm1, %ymm1	/* columns i+4..i+7           */
	movq	%rbx, %rdx		/* rows left                  */

.Lmvt_b8_rows:
	vmovupd	(%rdi), %ymm2		/* A[j][i..i+3]               */
	vmovupd	32(%rdi), %ymm3		/* A[j][i+4..i+7]             */
	vbroadcastsd (%rcx), %ymm4	/* all lanes = y_2[j]         */
	vmulpd	%ymm4, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmulpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1
	addq	%r13, %rdi		/* next row                    */
	addq	$8, %rcx		/* next y_2[j]                 */
	decq	%rdx
	jnz	.Lmvt_b8_rows

	leaq	(%r14, %r9), %r10	/* &x2[i] block                */
	vmovupd	(%r10), %ymm2
	vmovupd	32(%r10), %ymm3
	vaddpd	%ymm0, %ymm2, %ymm2
	vaddpd	%ymm1, %ymm3, %ymm3
	vmovupd	%ymm2, (%r10)
	vmovupd	%ymm3, 32(%r10)

	addq	$64, %r9		/* next 8 columns              */
	decq	%r8
	jnz	.Lmvt_b8

	/* ---- remainder: %r8 := n & 7 columns left ------------------ */
.Lmvt_b_rem:
	movq	%rbx, %r8
	andq	$7, %r8
	cmpq	$4, %r8
	jb	.Lmvt_b_scalar

	/* ---- (b) one 4-column block -------------------------------- */
	leaq	(%r12, %r9), %rdi
	movq	%r15, %rcx
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%rbx, %rdx

.Lmvt_b4_rows:
	vmovupd	(%rdi), %ymm2		/* A[j][i..i+3]                */
	vbroadcastsd (%rcx), %ymm4
	vmulpd	%ymm4, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	%r13, %rdi
	addq	$8, %rcx
	decq	%rdx
	jnz	.Lmvt_b4_rows

	leaq	(%r14, %r9), %r10
	vmovupd	(%r10), %ymm2
	vaddpd	%ymm0, %ymm2, %ymm2
	vmovupd	%ymm2, (%r10)

	addq	$32, %r9		/* skip 4 columns              */
	subq	$4, %r8

	/* ---- (c) remaining scalar columns (0..3) ------------------- */
.Lmvt_b_scalar:
	testq	%r8, %r8
	jz	.Lmvt_done
	leaq	(%r12, %r9), %rdi	/* &A[0][i]                    */
	leaq	(%r14, %r9), %r10	/* &x2[i]                      */

.Lmvt_b_col:
	vxorpd	%xmm12, %xmm12, %xmm12
	movq	%rdi, %rsi		/* A row pointer               */
	movq	%r15, %rcx		/* y_2 pointer                 */
	movq	%rbx, %rdx		/* rows left                   */

.Lmvt_b_col_rows:
	vmovsd	(%rsi), %xmm13		/* A[j][i]                     */
	vmulsd	(%rcx), %xmm13, %xmm13	/* * y_2[j]                   */
	vaddsd	%xmm13, %xmm12, %xmm12
	addq	%r13, %rsi		/* next row                    */
	addq	$8, %rcx		/* next y_2[j]                 */
	decq	%rdx
	jnz	.Lmvt_b_col_rows

	vaddsd	(%r10), %xmm12, %xmm12	/* add the previous x2[i]     */
	vmovsd	%xmm12, (%r10)
	addq	$8, %rdi		/* next column in A            */
	addq	$8, %r10		/* next x2 entry               */
	decq	%r8
	jnz	.Lmvt_b_col

	/* ---- epilogue ---------------------------------------------- */
.Lmvt_done:
	vzeroupper

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	mvt, .-mvt

	.section	.note.GNU-stack, "", @progbits
