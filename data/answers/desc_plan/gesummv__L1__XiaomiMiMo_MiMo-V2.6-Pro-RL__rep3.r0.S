/*  gesummv(n, alpha, beta, A, B, tmp, x, y)
 *
 *  System V AMD64 ABI:
 *      rdi  = n            (long)
 *      xmm0 = alpha        (double)
 *      xmm1 = beta         (double)
 *      rsi  = A            (n x n, row-major)
 *      rdx  = B            (n x n, row-major)
 *      rcx  = tmp          (n doubles, scratch)
 *      r8   = x            (n doubles)
 *      r9   = y            (n doubles, output)
 *
 *  For each row i:
 *      tmp[i] = sum_j A[i][j]*x[j]
 *      y[i]   = alpha*tmp[i] + beta*sum_j B[i][j]*x[j]
 *
 *  AVX (256-bit) inner loop over groups of 4 doubles, scalar tail 0..3.
 *  No calls, no stack traffic, no callee-saved registers, no FMA, no AVX-512.
 */

	.text
	.globl	gesummv
	.type	gesummv,@function
gesummv:
	/* rdi   = n          (kept unchanged for the whole call)
	 * rsi   = cursor A[i][0]
	 * rdx   = cursor B[i][0]
	 * rcx   = cursor tmp[i]
	 * r8    = base of x
	 * r9    = cursor y[i]
	 * xmm0  = alpha,  xmm1 = beta   (scalars, never touched)
	 * rax   = row counter (starts at n)
	 */
	mov	%rdi, %rax		/* rows left = n                        */

.Lrow:
	/* ---- per-row accumulator reset -------------------------------- */
	vxorpd	%ymm2, %ymm2, %ymm2	/* accA vector partials               */
	vxorpd	%ymm3, %ymm3, %ymm3	/* accB vector partials               */
	vxorpd	%xmm7, %xmm7, %xmm7	/* accA scalar tail                   */
	vxorpd	%xmm8, %xmm8, %xmm8	/* accB scalar tail                   */

	mov	%r8, %r10		/* x cursor restarts at x[0]          */

	/* ---- main vector loop: j = 0 .. 4*floor(n/4) - 1 -------------- */
	mov	%rdi, %r11
	shr	$2, %r11		/* r11 = n >> 2                       */
	test	%r11, %r11
	jz	.Lvec_done

.Lvec_loop:
	vmovupd	(%rsi), %ymm4		/* A[i][j .. j+3]                     */
	vmovupd	(%rdx), %ymm5		/* B[i][j .. j+3]                     */
	vmovupd	(%r10), %ymm6		/* x[j .. j+3]                        */
	vmulpd	%ymm6, %ymm4, %ymm4	/* A * x                              */
	vmulpd	%ymm6, %ymm5, %ymm5	/* B * x                              */
	vaddpd	%ymm4, %ymm2, %ymm2	/* accA += ...                        */
	vaddpd	%ymm5, %ymm3, %ymm3	/* accB += ...                        */
	add	$32, %rsi
	add	$32, %rdx
	add	$32, %r10
	dec	%r11
	jnz	.Lvec_loop

.Lvec_done:
	/* ---- scalar tail: j = 4*(n>>2) .. n-1  (0..3 elements) -------- */
	mov	%rdi, %r11
	and	$3, %r11		/* r11 = n & 3                        */
	test	%r11, %r11
	jz	.Ltail_done

.Ltail:
	vmovsd	(%rsi), %xmm4
	vmovsd	(%rdx), %xmm5
	vmovsd	(%r10), %xmm6
	vmulsd	%xmm6, %xmm4, %xmm4
	vmulsd	%xmm6, %xmm5, %xmm5
	vaddsd	%xmm4, %xmm7, %xmm7	/* tailA += A[i][j]*x[j]              */
	vaddsd	%xmm5, %xmm8, %xmm8	/* tailB += B[i][j]*x[j]              */
	add	$8, %rsi
	add	$8, %rdx
	add	$8, %r10
	dec	%r11
	jnz	.Ltail

.Ltail_done:
	/* ---- reduce accA (ymm2) to scalar sumA in xmm2 ---------------- */
	vextractf128	$1, %ymm2, %xmm4	/* high 128 bits               */
	vaddpd	%xmm4, %xmm2, %xmm2			/* 2 sums                      */
	vshufpd	$1, %xmm2, %xmm2, %xmm4			/* duplicate lane 1            */
	vaddsd	%xmm4, %xmm2, %xmm2			/* sumA vec = xmm2[0]          */
	vaddsd	%xmm7, %xmm2, %xmm2			/* + scalar tail               */

	/* ---- reduce accB (ymm3) to scalar sumB in xmm3 ---------------- */
	vextractf128	$1, %ymm3, %xmm4
	vaddpd	%xmm4, %xmm3, %xmm3
	vshufpd	$1, %xmm3, %xmm3, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3			/* sumB vec = xmm3[0]          */
	vaddsd	%xmm8, %xmm3, %xmm3			/* + scalar tail               */

	/* ---- tmp[i] = sumA;  y[i] = alpha*sumA + beta*sumB ------------ */
	vmovsd	%xmm2, (%rcx)		/* tmp[i] = sumA                      */
	vmulsd	%xmm0, %xmm2, %xmm5	/* alpha * sumA                       */
	vmulsd	%xmm1, %xmm3, %xmm6	/* beta  * sumB                       */
	vaddsd	%xmm6, %xmm5, %xmm5
	vmovsd	%xmm5, (%r9)		/* y[i]                               */

	/* ---- advance per-row cursors and loop ------------------------- */
	add	$8, %rcx		/* next tmp[i]                        */
	add	$8, %r9			/* next y[i]                          */
	/* rsi / rdx already point at A[i+1][0] / B[i+1][0]               */
	dec	%rax
	jnz	.Lrow

	vzeroupper
	ret

	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
