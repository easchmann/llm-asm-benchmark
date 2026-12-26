/*
 * void bicg(long m, long n, const double *A, double *s,
 *           double *q, const double *p, const double *r);
 *
 * A : n x m matrix, row major:  element (i,j) = A[i*m + j]
 *
 *   s[j] = sum_{i=0}^{n-1} A[i][j] * r[i]      (A^T * r)
 *   q[i] = sum_{j=0}^{m-1} A[i][j] * p[j]      (A   * p)
 *
 * s is output only -> it must be zeroed before accumulating into it.
 * p, r, A are read only.  No arrays overlap.
 *
 * System V AMD64:  rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 8(%rsp)=r
 *
 * Registers:
 *   rdi   = m                        (invariant)
 *   rsi   = rows remaining (n, n-1, ...)
 *   rdx   = byte ptr to current row of A
 *   rcx   = byte ptr to s[0]
 *   r8    = byte ptr to q[i]
 *   r9    = byte ptr to p[0]
 *   r10   = byte ptr to r[i]
 *   rax   = column index j in current row
 *   r11   = loop counter
 *   ymm7  = r[i] broadcast, xmm11 = r[i] scalar
 *   ymm0/ymm1 = q[i] partial sums, xmm12 = q[i] scalar tail
 */

	.file	"bicg.S"
	.text
	.globl	bicg
	.type	bicg, @function

bicg:
	movq	8(%rsp), %r10			/* &r[0] (7th argument)   */

	/* ---------------------------------------------------------------- *
	 *  Zero out s[0 .. m-1] : s is an output array with undefined       *
	 *  initial contents, so we must initialize it before accumulating.  *
	 * ---------------------------------------------------------------- */
	vxorpd		%ymm0, %ymm0, %ymm0
	xorl		%eax, %eax
	movq		%rdi, %r11
	shrq		$3, %r11
	testq		%r11, %r11
	jz		.Lz_tail

	.p2align 4
.Lz_vec:
	vmovupd		%ymm0, (%rcx,%rax,8)
	vmovupd		%ymm0, 32(%rcx,%rax,8)
	addq		$8, %rax
	decq		%r11
	jnz		.Lz_vec

.Lz_tail:
	movq		%rdi, %r11
	subq		%rax, %r11
	jz		.Lz_done

	.p2align 4
.Lz_scalar:
	vmovsd		%xmm0, (%rcx,%rax,8)
	addq		$1, %rax
	decq		%r11
	jnz		.Lz_scalar

.Lz_done:

	/* ---------------------------------------------------------------- *
	 *  Main loop over the n rows of A                                   *
	 * ---------------------------------------------------------------- */
	.p2align 4
.Lrow:
	vbroadcastsd	(%r10), %ymm7		/* alpha = r[i] broadcast  */
	vmovsd		(%r10), %xmm11		/* alpha scalar copy       */

	vxorpd		%ymm0, %ymm0, %ymm0	/* dot accumulators        */
	vxorpd		%ymm1, %ymm1, %ymm1
	vxorpd		%xmm12, %xmm12, %xmm12	/* tail dot accumulator    */

	movq		%rdi, %r11
	shrq		$3, %r11		/* m/8 vector iterations   */
	xorl		%eax, %eax		/* j = 0                   */
	testq		%r11, %r11
	jz		.Ltail

	.p2align 4
.Lvloop:
	/* load A[i][j..j+7] */
	vmovupd		(%rdx,%rax,8), %ymm2	/* A[i][j..j+3]            */
	vmovupd		32(%rdx,%rax,8), %ymm3	/* A[i][j+4..j+7]          */

	/* load p[j..j+7] */
	vmovupd		(%r9,%rax,8), %ymm4
	vmovupd		32(%r9,%rax,8), %ymm5

	/* s[j..j+7] += A[i][j..j+7] * alpha */
	vmulpd		%ymm7, %ymm2, %ymm6
	vmulpd		%ymm7, %ymm3, %ymm10
	vaddpd		(%rcx,%rax,8), %ymm6, %ymm6
	vaddpd		32(%rcx,%rax,8), %ymm10, %ymm10
	vmovupd		%ymm6, (%rcx,%rax,8)
	vmovupd		%ymm10, 32(%rcx,%rax,8)

	/* q[i] partial sums: A[i][j..j+7] * p[j..j+7] */
	vmulpd		%ymm4, %ymm2, %ymm2
	vaddpd		%ymm2, %ymm0, %ymm0
	vmulpd		%ymm5, %ymm3, %ymm3
	vaddpd		%ymm3, %ymm1, %ymm1

	addq		$8, %rax
	decq		%r11
	jnz		.Lvloop

	/* ---------------- remaining 0..7 elements, scalar ---------------- */
.Ltail:
	movq		%rdi, %r11
	subq		%rax, %r11		/* m - j */
	jz		.Ltail_done

	.p2align 4
.Lscalar:
	vmovsd		(%rdx,%rax,8), %xmm2	/* a = A[i][j]             */
	vmulsd		%xmm11, %xmm2, %xmm3	/* a * alpha               */
	vaddsd		(%rcx,%rax,8), %xmm3, %xmm3
	vmovsd		%xmm3, (%rcx,%rax,8)	/* s[j] += a * alpha       */

	vmovsd		(%r9,%rax,8), %xmm6	/* p[j]                    */
	vmulsd		%xmm6, %xmm2, %xmm6	/* a * p[j]                */
	vaddsd		%xmm12, %xmm6, %xmm12
	addq		$1, %rax
	decq		%r11
	jnz		.Lscalar

.Ltail_done:
	/* horizontal reduction of the dot accumulators -> q[i] */
	vaddpd		%ymm1, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd		%xmm0, %xmm1, %xmm0
	vhaddpd		%xmm0, %xmm0, %xmm0
	vaddsd		%xmm12, %xmm0, %xmm0
	vmovsd		%xmm0, (%r8)		/* q[i] = ...              */

	addq		$8, %r10		/* &r[i+1]                 */
	addq		$8, %r8			/* &q[i+1]                 */
	leaq		(%rdx,%rdi,8), %rdx	/* next row of A           */
	decq		%rsi			/* rows left               */
	jnz		.Lrow

	ret

	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
