/*
 * void atax(long m, long n, const double *A, const double *x, double *y, double *tmp);
 *
 * y = A^T * (A * x),  A is m x n row-major.
 * System V AMD64:  rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
 *
 * AVX / AVX2 only (no AVX-512, no FMA).  Uses no stack and no callee-saved
 * registers, calls no other function.
 */

	.file	"atax.S"
	.text
	.p2align 4
	.globl	atax
	.type	atax, @function
atax:
	/*
	 * Register roles inside the function:
	 *   rdi = rows left to process
	 *   rsi = n (kept; used as loop limit, byte stride of a row = 8*n)
	 *   rdx = pointer to the current row of A
	 *   rcx = x  (never changes)
	 *   r8  = y  (never changes)
	 *   r9  = pointer to the current tmp[i]
	 *   r10 = column index j
	 *   r11 = n & ~3  -> number of columns handled by the vector loops
	 */
	mov	%rsi, %r11
	and	$-4, %r11		/* r11 = n - (n % 4) */

	/* -----------------------------------------------------------------
	 * y is output-only: initialise it to zero first.
	 * ----------------------------------------------------------------- */
	vpxor	%xmm0, %xmm0, %xmm0
	xor	%r10, %r10

.Lclear_vec:
	cmp	%r11, %r10
	jge	.Lclear_scal		/* n < 4  ->  r11 == 0 and this is skipped */
	vmovupd	%ymm0, (%r8, %r10, 8)	/* y[j..j+3] = 0  (unaligned store) */
	add	$4, %r10
	jmp	.Lclear_vec

.Lclear_scal:
	cmp	%rsi, %r10
	jge	.Lrows_start
	vmovsd	%xmm0, (%r8, %r10, 8)	/* y[j] = 0 for the n%4 leftovers */
	add	$1, %r10
	jmp	.Lclear_scal

	/* -----------------------------------------------------------------
	 * Main loop over the rows of A.
	 * ----------------------------------------------------------------- */
.Lrows_start:
	test	%rdi, %rdi
	jle	.Ldone			/* defensive: spec guarantees m >= 1 */

.Lrow_loop:
	/* ----- tmp[i] = dot(A[i], x) ---------------------------------- */
	vpxor	%ymm1, %ymm1, %ymm1	/* four partial sums in ymm1 */
	xor	%r10, %r10

.Ldot_vec:
	cmp	%r11, %r10
	jge	.Ldot_reduce
	vmovupd	(%rdx, %r10, 8), %ymm2	/* A[i][j..j+3] */
	vmovupd	(%rcx, %r10, 8), %ymm3	/* x[j..j+3]    */
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	add	$4, %r10
	jmp	.Ldot_vec

.Ldot_reduce:
	/* horizontal reduction of ymm1 into xmm1[0] */
	vextractf128	$1, %ymm1, %xmm2	/* upper 128 bits */
	vaddpd	%xmm2, %xmm1, %xmm1		/* [l0+h0, l1+h1], upper 128 cleared */
	vpermilpd	$1, %xmm1, %xmm2	/* swap the two lanes */
	vaddsd	%xmm2, %xmm1, %xmm1		/* xmm1[0] = full sum */

	/* scalar tail of the dot product;  r10 currently equals r11 */
.Ldot_scal:
	cmp	%rsi, %r10
	jge	.Ldot_store
	vmovsd	(%rdx, %r10, 8), %xmm2
	vmovsd	(%rcx, %r10, 8), %xmm3
	vmulsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	add	$1, %r10
	jmp	.Ldot_scal

.Ldot_store:
	vmovsd	%xmm1, (%r9)		/* tmp[i] = s */

	/* ----- y += s * A[i] ----------------------------------------- */
	vbroadcastsd	(%r9), %ymm1	/* s in all four lanes */
	xor	%r10, %r10

.Ly_vec:
	cmp	%r11, %r10
	jge	.Ly_scal
	vmovupd	(%rdx, %r10, 8), %ymm2	/* A[i][j..j+3] */
	vmulpd	%ymm1, %ymm2, %ymm2	/* s * A[i][j..j+3] */
	vmovupd	(%r8, %r10, 8), %ymm3	/* y[j..j+3] */
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8, %r10, 8)
	add	$4, %r10
	jmp	.Ly_vec

.Ly_scal:
	cmp	%rsi, %r10
	jge	.Lrow_next
	vmovsd	(%rdx, %r10, 8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2	/* s * A[i][j] */
	vmovsd	(%r8, %r10, 8), %xmm3
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8, %r10, 8)
	add	$1, %r10
	jmp	.Ly_scal

.Lrow_next:
	lea	(%rdx, %rsi, 8), %rdx	/* advance to the next row: A += n */
	add	$8, %r9			/* next tmp[i] */
	dec	%rdi
	jnz	.Lrow_loop

.Ldone:
	vzeroupper
	ret

	.size	atax, .-atax
	.section	.note.GNU-stack,"",@progbits
