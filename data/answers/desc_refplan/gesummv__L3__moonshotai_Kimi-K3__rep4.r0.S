/* void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * System V AMD64 calling convention:
 *   rdi = n, xmm0 = alpha, xmm1 = beta,
 *   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
 *
 * y = alpha * (A * x) + beta * (B * x);  tmp[i] = (A * x)[i].
 * Only caller-saved registers are used; no stack frame.
 */
	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	movq	%rdi, %rax
	andq	$-4, %rax		/* rax = n & -4 : bound of the 4-wide vector part */
	xorl	%r10d, %r10d		/* r10 = i = 0 */

.Lrow_loop:
	cmpq	%rdi, %r10
	jge	.Lfunction_done		/* while (i < n) */

	vxorpd	%ymm2, %ymm2, %ymm2	/* ymm2 = partial sums for row of A */
	vxorpd	%ymm3, %ymm3, %ymm3	/* ymm3 = partial sums for row of B */
	xorl	%r11d, %r11d		/* r11 = j = 0 */

	/* Vector part: four columns at a time. */
.Lvector_loop:
	cmpq	%rax, %r11
	jge	.Lvector_done		/* while (j < n & -4) */
	vmovupd	(%r8,%r11,8), %ymm4	/* x[j..j+3] */
	vmovupd	(%rsi,%r11,8), %ymm5	/* A[i][j..j+3] */
	vmulpd	%ymm5, %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2
	vmovupd	(%rdx,%r11,8), %ymm5	/* B[i][j..j+3] */
	vmulpd	%ymm5, %ymm4, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3
	addq	$4, %r11
	jmp	.Lvector_loop

.Lvector_done:
	/* Reduce ymm2 to a scalar in xmm2. */
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2
	/* Reduce ymm3 to a scalar in xmm3. */
	vextractf128	$1, %ymm3, %xmm4
	vaddpd	%xmm4, %xmm3, %xmm3
	vunpckhpd	%xmm3, %xmm3, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3

	/* Scalar part: remaining columns (j < n). */
.Lscalar_loop:
	cmpq	%rdi, %r11
	jge	.Lscalar_done		/* while (j < n) */
	vmovsd	(%r8,%r11,8), %xmm4	/* x[j] */
	vmulsd	(%rsi,%r11,8), %xmm4, %xmm5	/* A[i][j] * x[j] */
	vaddsd	%xmm5, %xmm2, %xmm2
	vmulsd	(%rdx,%r11,8), %xmm4, %xmm5	/* B[i][j] * x[j] */
	vaddsd	%xmm5, %xmm3, %xmm3
	addq	$1, %r11
	jmp	.Lscalar_loop

.Lscalar_done:
	vmovsd	%xmm2, (%rcx,%r10,8)	/* tmp[i] = (A * x)[i] */
	vmulsd	%xmm0, %xmm2, %xmm2	/* alpha * (A * x)[i] */
	vmulsd	%xmm1, %xmm3, %xmm3	/* beta  * (B * x)[i] */
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9,%r10,8)	/* y[i] = alpha*Ax + beta*Bx */
	addq	$1, %r10
	leaq	(%rsi,%rdi,8), %rsi	/* advance to next row of A */
	leaq	(%rdx,%rdi,8), %rdx	/* advance to next row of B */
	jmp	.Lrow_loop

.Lfunction_done:
	vzeroupper
	ret
	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
