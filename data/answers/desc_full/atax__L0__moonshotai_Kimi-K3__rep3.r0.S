/* atax: void atax(long m, long n, const double *A, const double *x,
 *                   double *y, double *tmp)
 *
 * System V AMD64 ABI:
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * Uses AVX (4 doubles per vector). No external calls.
 */
	.text
	.globl	atax
	.type	atax, @function
atax:
	pushq	%rbx

	vxorpd	%ymm0, %ymm0, %ymm0		/* ymm0 = 0.0 */
	movq	%rsi, %r10
	andq	$-4, %r10			/* r10 = n rounded down to a multiple of 4 */

	/* -----------------------------------------------------------
	 * for (j = 0; j < n; j++) y[j] = 0.0;
	 * --------------------------------------------------------- */
	xorq	%rax, %rax			/* j = 0 */
.Ly_vec:
	cmpq	%r10, %rax
	jge	.Ly_scalar
	vmovupd	%ymm0, (%r8,%rax,8)
	addq	$4, %rax
	jmp	.Ly_vec
.Ly_scalar:
	cmpq	%rsi, %rax
	jge	.Ly_done
	vmovsd	%xmm0, (%r8,%rax,8)
	incq	%rax
	jmp	.Ly_scalar
.Ly_done:

	xorq	%rbx, %rbx			/* i = 0 */
	movq	%rdx, %r11			/* r11 = &A[i*n] (current row) */

.Louter:
	/* -----------------------------------------------------------
	 * tmp[i] = 0;
	 * for (j = 0; j < n; j++) tmp[i] += A[i*n+j] * x[j];
	 * --------------------------------------------------------- */
	vxorpd	%ymm1, %ymm1, %ymm1		/* vector accumulator */
	xorq	%rax, %rax			/* j = 0 */
.Ldot_vec:
	cmpq	%r10, %rax
	jge	.Ldot_reduce
	vmovupd	(%r11,%rax,8), %ymm2		/* A[i*n+j .. j+3] */
	vmulpd	(%rcx,%rax,8), %ymm2, %ymm2	/* * x[j .. j+3] */
	vaddpd	%ymm2, %ymm1, %ymm1
	addq	$4, %rax
	jmp	.Ldot_vec
.Ldot_reduce:
	/* horizontal sum of the 4 lanes of ymm1 into xmm1 (low) */
	vextractf128	$1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1		/* [l0+l2, l1+l3] */
	vunpckhpd	%xmm1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1		/* scalar total */
.Ldot_scalar:
	cmpq	%rsi, %rax
	jge	.Ldot_done
	vmovsd	(%r11,%rax,8), %xmm2
	vmulsd	(%rcx,%rax,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	incq	%rax
	jmp	.Ldot_scalar
.Ldot_done:
	vmovsd	%xmm1, (%r9,%rbx,8)		/* tmp[i] = sum */
	vbroadcastsd	(%r9,%rbx,8), %ymm2	/* splat tmp[i] into all 4 lanes */

	/* -----------------------------------------------------------
	 * for (j = 0; j < n; j++) y[j] += A[i*n+j] * tmp[i];
	 * --------------------------------------------------------- */
	xorq	%rax, %rax			/* j = 0 */
.Lupd_vec:
	cmpq	%r10, %rax
	jge	.Lupd_scalar
	vmovupd	(%r11,%rax,8), %ymm3		/* A[i*n+j .. j+3] */
	vmulpd	%ymm2, %ymm3, %ymm3		/* * tmp[i] */
	vaddpd	(%r8,%rax,8), %ymm3, %ymm3	/* + y[j .. j+3] */
	vmovupd	%ymm3, (%r8,%rax,8)
	addq	$4, %rax
	jmp	.Lupd_vec
.Lupd_scalar:
	cmpq	%rsi, %rax
	jge	.Lupd_done
	vmovsd	(%r11,%rax,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3		/* low lane of xmm2 = tmp[i] */
	vaddsd	(%r8,%rax,8), %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%rax,8)
	incq	%rax
	jmp	.Lupd_scalar
.Lupd_done:

	leaq	(%r11,%rsi,8), %r11		/* advance to next row of A */
	incq	%rbx
	cmpq	%rdi, %rbx
	jl	.Louter				/* i < m */

	popq	%rbx
	vzeroupper
	ret
	.size	atax, .-atax

	.section	.note.GNU-stack,"",@progbits
