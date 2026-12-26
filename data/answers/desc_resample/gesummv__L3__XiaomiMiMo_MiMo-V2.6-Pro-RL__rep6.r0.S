/*
 * gesummv
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 *   A, B : n x n matrices, row-major  (element (i,j) at A[i*n+j])
 *   tmp, x, y : n-element vectors
 *
 *   sA = sum_j A[i][j]*x[j]
 *   sB = sum_j B[i][j]*x[j]
 *   tmp[i] = sA                      (tmp is scratch)
 *   y[i]   = alpha*sA + beta*sB
 *
 * Implementation (x86-64, System V, GNU assembler / AT&T):
 *   - AVX2 inner loops, 4 doubles per ymm register, unrolled by 8.
 *   - a 4-wide tail loop plus a scalar tail, so that no load ever reads
 *     past the end of a row or of x (valid for every n >= 1).
 *   - every product is added to exactly one lane of one accumulator; the
 *     complete row result is obtained by adding all accumulators and then
 *     horizontally summing the 4 lanes, so any n works.
 *
 * No function calls, no AVX-512.
 */

	.text
	.globl	gesummv
	.type	gesummv, @function
	.p2align 4
gesummv:
	/* ABI incoming arguments
	 *   rdi            = n
	 *   xmm0           = alpha
	 *   xmm1           = beta
	 *   rsi            = A
	 *   rdx            = B
	 *   rcx            = tmp
	 *   r8             = x
	 *   r9             = y
	 */
	pushq	%r12			/* only callee-saved register touched */

	vbroadcastsd	%xmm0, %ymm12	/* ymm12 = alpha  (all lanes) */
	vbroadcastsd	%xmm1, %ymm13	/* ymm13 = beta   (all lanes) */

	testq	%rdi, %rdi
	jle	.Lexit

	leaq	-8(%rdi), %r10		/* r10 = n-8 : bound of the 8-wide loop      */
	leaq	-4(%rdi), %r11		/* r11 = n-4 : bound of the 4-wide loop      */
	movq	%rdi, %r12		/* rows still to do                          */

	.p2align 4
.Lrow:
	/* row-local accumulators ---------------------------------------- */
	vxorpd	%ymm8,  %ymm8,  %ymm8	/* accA0 : A products, 1st chunk */
	vxorpd	%ymm9,  %ymm9,  %ymm9	/* accA1 : A products, 2nd chunk */
	vxorpd	%ymm10, %ymm10, %ymm10	/* accB0 : B products, 1st chunk */
	vxorpd	%ymm11, %ymm11, %ymm11	/* accB1 : B products, 2nd chunk */
	vxorpd	%xmm14, %xmm14, %xmm14	/* scalar tail: A               */
	vxorpd	%xmm15, %xmm15, %xmm15	/* scalar tail: B               */

	xorl	%eax, %eax		/* j = 0 */
	cmpq	%r10, %rax		/* j <= n-8 ? */
	jg	.Ltail4

	/* ---- main loop: 8 elements per iteration ---------------------- */
	.p2align 4
.Lloop8:
	vmovupd	(%rsi,%rax,8),    %ymm0	/* A[i][j..j+3]   */
	vmovupd	32(%rsi,%rax,8),  %ymm1	/* A[i][j+4..j+7] */
	vmovupd	(%rdx,%rax,8),    %ymm4	/* B[i][j..j+3]   */
	vmovupd	32(%rdx,%rax,8),  %ymm5	/* B[i][j+4..j+7] */
	vmovupd	(%r8,%rax,8),     %ymm2	/* x[j..j+3]      */
	vmovupd	32(%r8,%rax,8),   %ymm3	/* x[j+4..j+7]    */

	vmulpd	%ymm2, %ymm0, %ymm6
	vmulpd	%ymm3, %ymm1, %ymm7
	vaddpd	%ymm8, %ymm6, %ymm8
	vaddpd	%ymm9, %ymm7, %ymm9

	vmulpd	%ymm2, %ymm4, %ymm6
	vmulpd	%ymm3, %ymm5, %ymm7
	vaddpd	%ymm10, %ymm6, %ymm10
	vaddpd	%ymm11, %ymm7, %ymm11

	addq	$8, %rax
	cmpq	%r10, %rax
	jle	.Lloop8

	/* ---- 4-wide tail: at most one iteration ----------------------- */
.Ltail4:
	cmpq	%r11, %rax		/* j <= n-4 ? */
	jg	.Ltail1

.Lloop4:
	vmovupd	(%rsi,%rax,8),  %ymm0
	vmovupd	(%rdx,%rax,8),  %ymm4
	vmovupd	(%r8,%rax,8),   %ymm2

	vmulpd	%ymm2, %ymm0, %ymm6
	vaddpd	%ymm8, %ymm6, %ymm8
	vmulpd	%ymm2, %ymm4, %ymm6
	vaddpd	%ymm10, %ymm6, %ymm10

	addq	$4, %rax
	cmpq	%r11, %rax
	jle	.Lloop4

	/* ---- scalar tail: 0..3 elements ------------------------------ */
.Ltail1:
	cmpq	%rdi, %rax		/* j < n ? */
	jge	.Lsum

.Lloop1:
	vmovsd	(%rsi,%rax,8), %xmm0
	vmovsd	(%r8,%rax,8),  %xmm2
	vmovsd	(%rdx,%rax,8), %xmm4

	vmulsd	%xmm2, %xmm0, %xmm6
	vaddsd	%xmm14, %xmm6, %xmm14
	vmulsd	%xmm2, %xmm4, %xmm6
	vaddsd	%xmm15, %xmm6, %xmm15

	addq	$1, %rax
	cmpq	%rdi, %rax
	jl	.Lloop1

	/* ---- finish the row ------------------------------------------- */
.Lsum:
	/* merge the two chunk accumulators of each matrix */
	vaddpd	%ymm9,  %ymm8,  %ymm8
	vaddpd	%ymm11, %ymm10, %ymm10

	/* horizontal sum of ymm8 -> xmm8[0] */
	vextractf128	$1, %ymm8, %xmm0
	vaddpd	%xmm0, %xmm8, %xmm8
	vpermilpd	$1, %xmm8, %xmm0
	vaddpd	%xmm0, %xmm8, %xmm8

	/* horizontal sum of ymm10 -> xmm10[0] */
	vextractf128	$1, %ymm10, %xmm1
	vaddpd	%xmm1, %xmm10, %xmm10
	vpermilpd	$1, %xmm10, %xmm1
	vaddpd	%xmm1, %xmm10, %xmm10

	/* add the leftovers accumulated in the scalar tail */
	vaddsd	%xmm14, %xmm8,  %xmm8		/* dotA = A row . x */
	vaddsd	%xmm15, %xmm10, %xmm10		/* dotB = B row . x */

	/* tmp[i] = dotA  (scratch intermediate) */
	vmovsd	%xmm8, (%rcx)

	/* y[i] = alpha*dotA + beta*dotB */
	vmulsd	%xmm12, %xmm8,  %xmm8		/* alpha * dotA */
	vmulsd	%xmm13, %xmm10, %xmm10		/* beta  * dotB */
	vaddsd	%xmm10, %xmm8,  %xmm8
	vmovsd	%xmm8, (%r9)

	/* advance to the next row */
	leaq	(%rsi,%rdi,8), %rsi		/* A row += n */
	leaq	(%rdx,%rdi,8), %rdx		/* B row += n */
	addq	$8, %rcx			/* tmp + 1    */
	addq	$8, %r9				/* y   + 1    */
	subq	$1, %r12
	jnz	.Lrow

.Lexit:
	popq	%r12
	ret

	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
