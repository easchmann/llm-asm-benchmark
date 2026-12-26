/* atax: y = A^T (A x), with tmp = A x as scratch.
 *
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * Register use:
 *   rdx  = pointer to current row of A (advances 8*n per row)
 *   r9   = pointer to tmp[i]          (advances 8 per row)
 *   rdi  = remaining row count
 *   r11  = n & -4 (end of 4-wide vector part)
 *   r10  = column index j
 * All registers used are caller-saved; the stack is untouched.
 */

	.text
	.globl	atax
	.type	atax, @function
atax:
	movq	%rsi, %r11
	andq	$-4, %r11		/* r11 = n rounded down to multiple of 4 */

	/* ---- clear y[0..n-1] (initial contents undefined) ---- */
	vxorpd	%ymm0, %ymm0, %ymm0
	xorq	%r10, %r10
.Lclear_vec:
	cmpq	%r11, %r10
	jge	.Lclear_scalar
	vmovupd	%ymm0, (%r8,%r10,8)
	addq	$4, %r10
	jmp	.Lclear_vec
.Lclear_scalar:
	cmpq	%rsi, %r10
	jge	.Lrow_loop		/* m >= 1, row loop runs at least once */
	vmovsd	%xmm0, (%r8,%r10,8)
	incq	%r10
	jmp	.Lclear_scalar

	/* ---- one iteration per row i ---- */
.Lrow_loop:
	/* (a) s = dot(A[i][0..n-1], x[0..n-1]) */
	vxorpd	%ymm0, %ymm0, %ymm0	/* 4 lane partial sums */
	xorq	%r10, %r10
.Ldot_vec:
	cmpq	%r11, %r10
	jge	.Ldot_reduce
	vmovupd	(%rdx,%r10,8), %ymm1
	vmulpd	(%rcx,%r10,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r10
	jmp	.Ldot_vec
.Ldot_reduce:
	vextractf128 $1, %ymm0, %xmm1	/* fold 4 lanes into one scalar */
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
.Ldot_scalar:
	cmpq	%rsi, %r10
	jge	.Ldot_done
	vmovsd	(%rdx,%r10,8), %xmm1
	vmulsd	(%rcx,%r10,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r10
	jmp	.Ldot_scalar
.Ldot_done:
	vmovsd	%xmm0, (%r9)		/* tmp[i] = s */

	/* (c) y[j] += A[i][j] * s for all j */
	vbroadcastsd (%r9), %ymm2
	xorq	%r10, %r10
.Lupd_vec:
	cmpq	%r11, %r10
	jge	.Lupd_scalar
	vmovupd	(%rdx,%r10,8), %ymm1
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	(%r8,%r10,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%r8,%r10,8)
	addq	$4, %r10
	jmp	.Lupd_vec
.Lupd_scalar:
	cmpq	%rsi, %r10
	jge	.Lrow_next
	vmovsd	(%rdx,%r10,8), %xmm1
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	(%r8,%r10,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r8,%r10,8)
	incq	%r10
	jmp	.Lupd_scalar

	/* (d) advance to next row */
.Lrow_next:
	leaq	(%rdx,%rsi,8), %rdx	/* A += n */
	addq	$8, %r9			/* tmp++ */
	decq	%rdi
	jnz	.Lrow_loop

	vzeroupper
	ret
	.size	atax, .-atax

	.section .note.GNU-stack,"",@progbits
