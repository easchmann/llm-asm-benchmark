/* atax : void atax(long m, long n, const double *A, const double *x,
                    double *y, double *tmp)
 *
 * Computes y = A^T (A x)  with A stored row-major (m x n).
 * A row major element (i,j) is A[i*n + j].
 *   rdi = m   rsi = n   rdx = A   rcx = x   r8 = y   r9 = tmp
 *
 * y is cleared first (it is output only), then for every row i
 *   s     = dot(A[i], x)          (stored into tmp[i])
 *   y    += s * A[i]
 *
 * Only caller-saved registers are used; the stack is untouched.
 * AVX (256-bit) is used where beneficial; all accesses are unaligned.
 */

	.text
	.p2align 4
	.globl	atax
	.type	atax, @function
atax:
	/* r11 = n rounded down to a multiple of 4 = n & ~3 */
	movq	%rsi, %r11
	andq	$-4, %r11

	/* ymm0 = 0.0, 0.0, 0.0, 0.0 */
	vpxor	%ymm0, %ymm0, %ymm0

	/* ---------- clear y (its value is undefined on entry) ---------- */
	xorl	%r10d, %r10d			/* j = 0 */
.Lclr_vec:
	cmpq	%r11, %r10
	jge	.Lclr_vec_done			/* skip if n < 4 */
	vmovupd	%ymm0, (%r8, %r10, 8)		/* y[j..j+3] = 0 */
	addq	$4, %r10
	jmp	.Lclr_vec
.Lclr_vec_done:
.Lclr_sca:
	cmpq	%rsi, %r10
	jge	.Lclr_sca_done			/* j == n */
	vmovsd	%xmm0, (%r8, %r10, 8)		/* y[j] = 0 */
	addq	$1, %r10
	jmp	.Lclr_sca
.Lclr_sca_done:

	/* ------------------------ row loop ---------------------------- */
	/* rdx : pointer to A[i][0], advances by 8*n per row           */
	/* rdi : rows remaining,  r9 : pointer to tmp[i]               */
.Lrow:

	/* ---- s = dot(A[i], x) ------------------------------------- */
	vpxor	%ymm1, %ymm1, %ymm1		/* 4-lane accumulator */
	xorl	%r10d, %r10d			/* j = 0 */
.Ldot_vec:
	cmpq	%r11, %r10
	jge	.Ldot_vec_done			/* j >= n & ~3 */
	vmovupd	(%rdx, %r10, 8), %ymm2		/* A[i][j..j+3]  */
	vmovupd	(%rcx, %r10, 8), %ymm3		/* x[j..j+3]     */
	vmulpd	%ymm3, %ymm2, %ymm2		/* products      */
	vaddpd	%ymm2, %ymm1, %ymm1		/* accumulate    */
	addq	$4, %r10
	jmp	.Ldot_vec
.Ldot_vec_done:

	/* horizontal sum of the 4 lanes -> scalar in xmm1[0] */
	vextractf128	$1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1		/* xmm1 = [a0+a2, a1+a3]      */
	vshufpd	$1, %xmm1, %xmm1, %xmm2		/* xmm2 = [a1+a3, a0+a2]      */
	vaddsd	%xmm2, %xmm1, %xmm1		/* xmm1[0] = full sum         */

.Ldot_sca:
	cmpq	%rsi, %r10
	jge	.Ldot_sca_done			/* j == n */
	vmovsd	(%rdx, %r10, 8), %xmm2		/* A[i][j] */
	vmulsd	(%rcx, %r10, 8), %xmm2, %xmm2	/* * x[j]  */
	vaddsd	%xmm2, %xmm1, %xmm1
	addq	$1, %r10
	jmp	.Ldot_sca
.Ldot_sca_done:

	/* tmp[i] = s */
	vmovsd	%xmm1, (%r9)

	/* ---- y += s * A[i] ---------------------------------------- */
	vbroadcastsd	(%r9), %ymm4		/* 4 copies of s */

	xorl	%r10d, %r10d			/* j = 0 */
.Lupd_vec:
	cmpq	%r11, %r10
	jge	.Lupd_vec_done
	vmovupd	(%rdx, %r10, 8), %ymm2		/* A[i][j..j+3]      */
	vmovupd	(%r8, %r10, 8), %ymm3		/* y[j..j+3]         */
	vmulpd	%ymm4, %ymm2, %ymm2		/* s * A[i][j..j+3]  */
	vaddpd	%ymm3, %ymm2, %ymm3		/* + y[j..j+3]       */
	vmovupd	%ymm3, (%r8, %r10, 8)
	addq	$4, %r10
	jmp	.Lupd_vec
.Lupd_vec_done:
.Lupd_sca:
	cmpq	%rsi, %r10
	jge	.Lupd_sca_done			/* j == n */
	vmovsd	(%rdx, %r10, 8), %xmm2		/* A[i][j] */
	vmulsd	%xmm4, %xmm2, %xmm2		/* * s     */
	vaddsd	(%r8, %r10, 8), %xmm2, %xmm2	/* + y[j]  */
	vmovsd	%xmm2, (%r8, %r10, 8)
	addq	$1, %r10
	jmp	.Lupd_sca
.Lupd_sca_done:

	/* next row : A += 8*n, tmp += 8, rows -= 1 */
	leaq	(%rdx, %rsi, 8), %rdx
	addq	$8, %r9
	subq	$1, %rdi
	jg	.Lrow

	/* done */
	vzeroupper
	ret

	.size	atax, .-atax

	.section	.note.GNU-stack,"",@progbits
