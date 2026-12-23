/*
 * mvt(long n, double *x1, double *x2,
 *     const double *y_1, const double *y_2, const double *A)
 *
 * x1 += A * y_1     (dot product per row)
 * x2 += A^T * y_2   (axpy per row)
 *
 * One descending pass over A: row i is a dot product for x1[i] and an
 * axpy contribution x2[j] += A[i][j]*y_2[i] for the whole row.
 *
 * Implementation notes / fixes w.r.t. the plan:
 *  - In the scalar tail the *A element* is multiplied by y_2[i] for x2
 *    (x2[j] += A[i][j]*y_2[i]); the plan's wording would have squared
 *    x2 itself, which is wrong.  The code below is the correct version.
 *  - The 4-double loop is written as a real loop; after the 8-double loop
 *    the remainder bytes are < 64, so at most one 32-byte iteration can
 *    run, but the back branch makes the structure unconditionally correct.
 * Only caller-saved GP registers are used (no pushes, no frame), all
 * memory accesses are unaligned VEX forms, no AVX-512, no FMA, no calls.
 */

	.text
	.globl	mvt
	.type	mvt, @function

mvt:
	/* rdi=n  rsi=x1  rdx=x2  rcx=y_1  r8=y_2  r9=A */
	leaq	(,%rdi,8), %rax		/* rax = 8*n = byte length of a row */
	.p2align 4

.Lrow:						/* per row i */
	vbroadcastsd	(%r8), %ymm8		/* ymm8 = y_2[i] in all lanes */
	vxorpd	%ymm6, %ymm6, %ymm6
	vxorpd	%ymm7, %ymm7, %ymm7
	vxorpd	%xmm9, %xmm9, %xmm9
	xorq	%r10, %r10			/* byte offset j inside row */
	movq	%rax, %r11			/* bytes left in this row    */

	.p2align 4
.Lmain8:					/* 8 doubles (64 B) per pass */
	cmpq	$64, %r11
	jb	.Lmain4
	vmovupd	(%r9,%r10), %ymm0		/* A[i][j..j+3]   */
	vmovupd	32(%r9,%r10), %ymm1		/* A[i][j+4..j+7] */
	vmovupd	(%rcx,%r10), %ymm2		/* y_1[j..j+3]    */
	vmovupd	32(%rcx,%r10), %ymm3		/* y_1[j+4..j+7]  */
	vmulpd	%ymm2, %ymm0, %ymm5		/* two independent dot chains */
	vaddpd	%ymm5, %ymm6, %ymm6
	vmulpd	%ymm3, %ymm1, %ymm5
	vaddpd	%ymm5, %ymm7, %ymm7
	vmulpd	%ymm8, %ymm0, %ymm0		/* A[i][j..j+3] * y_2[i] */
	vmulpd	%ymm8, %ymm1, %ymm1		/* A[i][j+4..j+7]* y_2[i] */
	vmovupd	(%rdx,%r10), %ymm4		/* x2[j..j+3]    */
	vmovupd	32(%rdx,%r10), %ymm5		/* x2[j+4..j+7]  */
	vaddpd	%ymm0, %ymm4, %ymm4
	vaddpd	%ymm1, %ymm5, %ymm5
	vmovupd	%ymm4, (%rdx,%r10)
	vmovupd	%ymm5, 32(%rdx,%r10)
	addq	$64, %r10
	subq	$64, %r11
	jmp	.Lmain8

	.p2align 4
.Lmain4:					/* 4 doubles (32 B) per pass */
	cmpq	$32, %r11
	jb	.Ltail
	vmovupd	(%r9,%r10), %ymm0		/* A[i][j..j+3] */
	vmovupd	(%rcx,%r10), %ymm2		/* y_1[j..j+3]  */
	vmulpd	%ymm2, %ymm0, %ymm5
	vaddpd	%ymm5, %ymm6, %ymm6
	vmulpd	%ymm8, %ymm0, %ymm0		/* A * y_2[i]   */
	vmovupd	(%rdx,%r10), %ymm4		/* x2[j..j+3]   */
	vaddpd	%ymm0, %ymm4, %ymm4
	vmovupd	%ymm4, (%rdx,%r10)
	addq	$32, %r10
	subq	$32, %r11
	jmp	.Lmain4

	.p2align 4
.Ltail:						/* n mod 4 scalar elements */
	testq	%r11, %r11
	jz	.Lrowend
	vmovsd	(%r9,%r10), %xmm10		/* A[i][j]                */
	vmulsd	%xmm8, %xmm10, %xmm12		/* A[i][j]*y_2[i]         */
	vmovsd	(%rdx,%r10), %xmm11		/* x2[j]                  */
	vaddsd	%xmm12, %xmm11, %xmm11
	vmovsd	%xmm11, (%rdx,%r10)		/* x2[j] += A[i][j]*y_2[i] */
	vmovsd	(%rcx,%r10), %xmm11		/* y_1[j]                 */
	vmulsd	%xmm11, %xmm10, %xmm12		/* A[i][j]*y_1[j]         */
	vaddsd	%xmm12, %xmm9, %xmm9		/* accumulate dot tail     */
	addq	$8, %r10
	subq	$8, %r11
	jmp	.Ltail

	.p2align 4
.Lrowend:
	/* reduce the dot product and update x1[i] once */
	vaddpd	%ymm7, %ymm6, %ymm6		/* combine both chains     */
	vextractf128	$1, %ymm6, %xmm11
	vaddpd	%xmm11, %xmm6, %xmm6		/* xmm6 = [a b | . .]      */
	vunpckhpd	%xmm6, %xmm6, %xmm10	/* xmm10 low = b           */
	vaddsd	%xmm10, %xmm6, %xmm6		/* xmm6 = a + b            */
	vaddsd	%xmm9, %xmm6, %xmm6		/* + scalar tail sum       */
	vmovsd	(%rsi), %xmm11
	vaddsd	%xmm6, %xmm11, %xmm11
	vmovsd	%xmm11, (%rsi)			/* x1[i] += row dot        */

	addq	%rax, %r9			/* next row of A           */
	addq	$8, %rsi			/* next x1 element         */
	addq	$8, %r8				/* next y_2 element        */
	subq	$1, %rdi			/* one row done            */
	jnz	.Lrow

	ret

	.size	mvt, .-mvt
	.section	.note.GNU-stack,"",@progbits
