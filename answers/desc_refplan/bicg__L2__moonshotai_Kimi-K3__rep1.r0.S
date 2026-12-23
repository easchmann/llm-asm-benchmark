	.text
	.globl	bicg
	.type	bicg, @function

/* void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 *   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
 *   A is n x m, row-major.  Computes s = A^T r and q = A p.
 *
 * Register use inside:
 *   rdx = current row of A (advances by 8*m per row)
 *   rsi = remaining row count          r10 = r (advances per row)
 *   r8  = q (advances per row)         r11 = m & -4 (vector bound)
 *   rax = column index j
 *   ymm2 = dot-product accumulator for q[i], ymm3 = r[i] broadcast
 * Only caller-saved registers are used; no calls are made.
 */
bicg:
	movq	8(%rsp), %r10		/* r10 = r (7th argument) */
	movq	%rdi, %r11
	andq	$-4, %r11		/* r11 = m & -4 */

	/* ---- clear s[0 .. m-1] (its contents are undefined) ---- */
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax		/* j = 0 */
.Lclr4:
	cmpq	%r11, %rax
	jge	.Lclr1
	vmovupd	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lclr4
.Lclr1:
	cmpq	%rdi, %rax
	jge	.Lclr_done
	vmovsd	%xmm0, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lclr1
.Lclr_done:

	/* ---- loop over the n rows of A ---- */
.Lrow:
	vxorpd	%ymm2, %ymm2, %ymm2	/* q accumulator = 0 */
	vbroadcastsd (%r10), %ymm3	/* ymm3 = r[i] in all lanes */
	xorl	%eax, %eax		/* j = 0 */

	/* vector part: 4 columns at a time */
.Lrow4:
	cmpq	%r11, %rax
	jge	.Lrow4_done
	vmovupd	(%rdx,%rax,8), %ymm0	/* A[i][j..j+3] */
	vmulpd	(%r9,%rax,8), %ymm0, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm2	/* acc += A[i][j..]*p[j..] */
	vmulpd	%ymm3, %ymm0, %ymm0	/* A[i][j..]*r[i] */
	vaddpd	(%rcx,%rax,8), %ymm0, %ymm1
	vmovupd	%ymm1, (%rcx,%rax,8)	/* s[j..] += A[i][j..]*r[i] */
	addq	$4, %rax
	jmp	.Lrow4
.Lrow4_done:

	/* horizontal sum of ymm2 -> low lane of xmm2 */
	vextractf128 $1, %ymm2, %xmm1
	vaddpd	%xmm1, %xmm2, %xmm2
	vunpckhpd %xmm2, %xmm2, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2

	/* scalar tail: remaining columns (also handles m < 4) */
.Lrow1:
	cmpq	%rdi, %rax
	jge	.Lrow1_done
	vmovsd	(%rdx,%rax,8), %xmm0	/* A[i][j] */
	vmulsd	(%r9,%rax,8), %xmm0, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2	/* acc += A[i][j]*p[j] */
	vmulsd	%xmm3, %xmm0, %xmm0	/* A[i][j]*r[i] (xmm3 low = r[i]) */
	vaddsd	(%rcx,%rax,8), %xmm0, %xmm1
	vmovsd	%xmm1, (%rcx,%rax,8)	/* s[j] += A[i][j]*r[i] */
	incq	%rax
	jmp	.Lrow1
.Lrow1_done:

	vmovsd	%xmm2, (%r8)		/* q[i] = dot(row i, p) */
	leaq	(%rdx,%rdi,8), %rdx	/* advance A by one row (m doubles) */
	addq	$8, %r10		/* advance r */
	addq	$8, %r8			/* advance q */
	decq	%rsi
	jne	.Lrow

	vzeroupper
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
