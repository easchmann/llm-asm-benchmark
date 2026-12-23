/* bicg.S
 *
 * void bicg(long m, long n, const double *A,
 *           double *s, double *q,
 *           const double *p, const double *r);
 *
 * A is n x m, row-major: A[i*m + j] == element (i,j).
 * s = A^T * r   (s has m elements)
 * q = A  * p    (q has n elements)
 *
 * System V AMD64 ABI:
 *   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
 *
 * Register allocation (only caller-saved registers are touched):
 *   rdi  : m                     (kept for the whole function)
 *   rsi  : remaining row count n
 *   rdx  : pointer to the current row of A
 *   rcx  : pointer to s (index base)
 *   r8   : pointer to q[i], advances one element per row
 *   r9   : pointer to p (index base)
 *   r10  : pointer to r[i], advances one element per row
 *   rax  : current column index j
 *   r11  : m & -4  (end of the 4-wide vector part)
 *   ymm2 : per-row accumulator for q[i] (4 partial dot products)
 *   ymm3 : r[i] broadcast to all four lanes
 *   ymm0 / ymm1 : temporaries
 */

	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	movq	8(%rsp), %r10		/* r base pointer */

	movq	%rdi, %r11
	andq	$-4, %r11		/* r11 = m & -4 = end of vector part */

	/* ---------------------------------------------------------------
	 * Zero out s[0 .. m-1]: its incoming contents are undefined.
	 * ------------------------------------------------------------- */
	xorl	%eax, %eax
	vxorpd	%ymm0, %ymm0, %ymm0
.Lclear_vec:
	cmpq	%r11, %rax
	jge	.Lclear_scalar
	vmovupd	%ymm0, (%rcx,%rax,8)	/* unaligned store of 4 zeroes */
	addq	$4, %rax
	jmp	.Lclear_vec

.Lclear_scalar:
	cmpq	%rdi, %rax
	jge	.Lclear_done
	movq	$0, (%rcx,%rax,8)	/* +0.0 is all-zero bits */
	incq	%rax
	jmp	.Lclear_scalar

.Lclear_done:
	/* ---------------------------------------------------------------
	 * Row loop: for i = 0 .. n-1
	 *     acc   = sum_j A[i][j] * p[j]      -> q[i]
	 *     s[j] += A[i][j] * r[i]
	 * ------------------------------------------------------------- */
.Lrows:
	testq	%rsi, %rsi
	jz	.Ldone

	vbroadcastsd (%r10), %ymm3	/* ymm3 = r[i] in every lane */
	vxorpd	%ymm2, %ymm2, %ymm2	/* clear row accumulator */

	xorl	%eax, %eax		/* j = 0 */

	/* ---- vector part: 4 columns per iteration ---- */
.Lvec:
	cmpq	%r11, %rax
	jge	.Lvec_done
	vmovupd	(%rdx,%rax,8), %ymm0		/* A[i][j .. j+3] */
	vmulpd	(%r9,%rax,8), %ymm0, %ymm1	/* A * p */
	vaddpd	%ymm1, %ymm2, %ymm2		/* accumulate into q */
	vmulpd	%ymm3, %ymm0, %ymm1		/* A * r[i] */
	vaddpd	(%rcx,%rax,8), %ymm1, %ymm1	/* s + A*r[i] */
	vmovupd	%ymm1, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lvec

.Lvec_done:
	/* ---- horizontal reduction of ymm2 into the low lane of xmm2 ----
	 * xmm2 = [a0 a1], extracted = [a2 a3]  ->  [a0+a2, a1+a3]
	 * then swap and add  ->  [S, S]
	 */
	vextractf128	$1, %ymm2, %xmm1
	vaddpd		%xmm1, %xmm2, %xmm2
	vpermilpd	$1, %xmm2, %xmm1
	vaddpd		%xmm1, %xmm2, %xmm2	/* low lane = full dot product */

	/* ---- scalar tail: j = r11 .. m-1 ---- */
.Lsca:
	cmpq	%rdi, %rax
	jge	.Lsca_done
	vmovsd	(%rdx,%rax,8), %xmm0		/* A[i][j] */
	vmulsd	(%r9,%rax,8), %xmm0, %xmm1	/* A[i][j] * p[j] */
	vaddsd	%xmm1, %xmm2, %xmm2		/* into the accumulator */
	vmulsd	%xmm3, %xmm0, %xmm1		/* A[i][j] * r[i] */
	vaddsd	(%rcx,%rax,8), %xmm1, %xmm1	/* s[j] + A[i][j]*r[i] */
	vmovsd	%xmm1, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lsca

.Lsca_done:
	vmovsd	%xmm2, (%r8)			/* q[i] = sum */

	/* ---- advance to the next row ---- */
	leaq	(%rdx,%rdi,8), %rdx		/* A += m elements */
	addq	$8, %r10			/* r++ */
	addq	$8, %r8				/* q++ */
	decq	%rsi
	jmp	.Lrows

.Ldone:
	vzeroupper
	ret

	.size	bicg, .-bicg
