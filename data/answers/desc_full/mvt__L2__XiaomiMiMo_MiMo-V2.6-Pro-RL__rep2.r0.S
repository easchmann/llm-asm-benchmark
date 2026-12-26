/*
 * mvt.S
 *
 *   void mvt(long n, double *x1, double *x2,
 *            const double *y_1, const double *y_2, const double *A);
 *
 *   x1 += A * y_1       (X(i) = X(i) + sum_j A(i,j) * Y(j))
 *   x2 += A^T * y_2     (X(j) = X(j) + sum_i A(i,j) * Y(i))
 *
 *   A is row-major, n x n. It is traversed once per row and both
 *   updates for that row are computed in the same pass.
 *
 *   x86-64, System V ABI, GNU assembler (AT&T). SSE2/AVX/AVX2 only.
 */

	.text
	.p2align 4
	.globl	mvt
	.type	mvt, @function
mvt:
	/*
	 * Arguments:
	 *   %rdi = n        %rsi = x1        %rdx = x2
	 *   %rcx = y_1      %r8  = y_2       %r9  = A
	 * Only caller-saved registers are used, so nothing is saved and no
	 * stack frame is needed.  %rdi is re-used as the row counter.
	 */
	leaq	(,%rdi,8), %r10		/* r10 = 8n : row stride in bytes  */
					/*         and end pointer offset  */

.Lrow:
	vbroadcastsd	(%r8), %ymm6	/* ymm6 = y_2[i] in all 4 lanes     */

	vxorpd	%ymm0, %ymm0, %ymm0	/* dot accumulators, 8 lanes total  */
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%xmm7, %xmm7, %xmm7	/* scalar remainder accumulator     */

	xorl	%eax, %eax		/* byte offset k inside the row     */
	movq	%r10, %r11
	andq	$-64, %r11		/* bytes done 8 doubles at a time   */
	je	.Ltail			/* n < 8 : nothing vectorizable     */

	.p2align 4
.Lvec:
	vmovupd	(%r9,%rax), %ymm2	/* A[i][k   .. k+3] */
	vmovupd	32(%r9,%rax), %ymm3	/* A[i][k+4 .. k+7] */

	/* x1[i] += sum_k A[i][k]*y_1[k] */
	vmovupd	(%rcx,%rax), %ymm4	/* y_1[k   .. k+3] */
	vmovupd	32(%rcx,%rax), %ymm5	/* y_1[k+4 .. k+7] */
	vmulpd	%ymm2, %ymm4, %ymm4
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1

	/* x2[k] += y_2[i]*A[i][k] */
	vmulpd	%ymm6, %ymm2, %ymm2
	vmulpd	%ymm6, %ymm3, %ymm3
	vmovupd	(%rdx,%rax), %ymm4	/* x2[k   .. k+3] */
	vmovupd	32(%rdx,%rax), %ymm5	/* x2[k+4 .. k+7] */
	vaddpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm3, %ymm5, %ymm5
	vmovupd	%ymm4, (%rdx,%rax)
	vmovupd	%ymm5, 32(%rdx,%rax)

	addq	$64, %rax
	cmpq	%r11, %rax
	jb	.Lvec

.Ltail:					/* at most 7 elements remain */
	cmpq	%r10, %rax
	jae	.Lreduce
	vmovsd	(%r9,%rax), %xmm2	/* A[i][k] */
	vmovsd	(%rcx,%rax), %xmm3	/* y_1[k]  */
	vmulsd	%xmm3, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm7, %xmm7	/* dot product tail            */
	vmulsd	%xmm6, %xmm2, %xmm2	/* y_2[i]*A[i][k]  (xmm6.0 = y_2[i]) */
	vaddsd	(%rdx,%rax), %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx,%rax)	/* x2[k] += ...                */
	addq	$8, %rax
	jmp	.Ltail

.Lreduce:				/* horizontal sum of the dot product */
	vaddpd	%ymm1, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	/* xmm0 = [a, b]       */
	vpermilpd	$1, %xmm0, %xmm1	/* xmm1 = [b, a]       */
	vaddsd	%xmm1, %xmm0, %xmm0	/* a + b              */
	vaddsd	%xmm7, %xmm0, %xmm0	/* + scalar tail      */
	vaddsd	(%rsi), %xmm0, %xmm0	/* + x1[i]            */
	vmovsd	%xmm0, (%rsi)

	addq	$8, %rsi		/* x1++    */
	addq	$8, %r8			/* y_2++   */
	addq	%r10, %r9		/* next row of A */
	decq	%rdi
	jnz	.Lrow

	vzeroupper
	ret
	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits
