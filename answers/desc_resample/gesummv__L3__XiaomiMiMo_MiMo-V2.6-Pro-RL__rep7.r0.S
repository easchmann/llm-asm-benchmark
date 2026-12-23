/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 *   y[i] = alpha * sum_j A[i,j]*x[j] + beta * sum_j B[i,j]*x[j]
 *
 * A, B are n x n, row-major (element (i,j) at index i*n + j).
 * tmp may be used as scratch (its final contents are not checked).
 *
 * System V AMD64 ABI arguments:
 *   %rdi = n,  %xmm0 = alpha,  %xmm1 = beta
 *   %rsi = A,  %rdx = B,  %rcx = tmp,  %r8 = x,  %r9 = y
 *
 * GNU as, AT&T syntax, x86-64 Linux.  Uses AVX (256-bit) only;
 * no AVX-512, no calls to other functions, no callee-saved registers.
 *
 * The two dot products of a row are evaluated in a single pass over the
 * row so that x is read only once per row.  Loads are unaligned-safe.
 * Packing the accumulation changes the FP summation order slightly with
 * respect to a naive scalar accumulation (last-bit differences only).
 */

	.text
	.globl	gesummv
	.p2align	4, 0x90
	.type	gesummv, @function

gesummv:
	testq	%rdi, %rdi
	jle	.Ldone

	leaq	(,%rdi,8), %r10		/* r10 = 8*n : byte offset of next row */

.Lrow:
	/* -------- initialise accumulators for row i -------- */
	xorq	%r11, %r11		/* r11 = byte index into the row / x */
	vxorpd	%ymm5, %ymm5, %ymm5	/* A partial sums, chunk 0 */
	vxorpd	%ymm6, %ymm6, %ymm6	/* A partial sums, chunk 1 */
	vxorpd	%ymm7, %ymm7, %ymm7	/* B partial sums, chunk 0 */
	vxorpd	%ymm12, %ymm12, %ymm12	/* B partial sums, chunk 1 */
	vxorpd	%xmm13, %xmm13, %xmm13	/* A scalar tail */
	vxorpd	%xmm14, %xmm14, %xmm14	/* B scalar tail */

	/* -------- vector loop: 8 doubles per iteration -------- */
.Lvec:
	leaq	64(%r11), %rax		/* rax = r11 + 64 */
	cmpq	%r10, %rax
	ja	.Lrest			/* fewer than 8 elements left */

	vmovupd	(%rsi,%r11), %ymm2	/* A row, elements 0..3 */
	vmovupd	(%rdx,%r11), %ymm3	/* B row, elements 0..3 */
	vmovupd	(%r8,%r11),  %ymm4	/* x    , elements 0..3 */
	vmulpd	%ymm4, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm5, %ymm5
	vmulpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm7, %ymm7

	vmovupd	32(%rsi,%r11), %ymm2	/* A row, elements 4..7 */
	vmovupd	32(%rdx,%r11), %ymm3	/* B row, elements 4..7 */
	vmovupd	32(%r8,%r11),  %ymm4	/* x    , elements 4..7 */
	vmulpd	%ymm4, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm6, %ymm6
	vmulpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm12, %ymm12

	movq	%rax, %r11
	jmp	.Lvec

.Lrest:
	cmpq	%r10, %r11
	jae	.Lsum

	/* -------- scalar remainder: 0..7 elements -------- */
.Lsca:
	vmovsd	(%rsi,%r11), %xmm2	/* A[i][j] */
	vmovsd	(%rdx,%r11), %xmm3	/* B[i][j] */
	vmovsd	(%r8,%r11),  %xmm4	/* x[j]    */
	vmulsd	%xmm4, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm13, %xmm13
	vmulsd	%xmm4, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm14, %xmm14
	addq	$8, %r11
	cmpq	%r10, %r11
	jb	.Lsca

	/* -------- horizontal sums -------- */
.Lsum:
	/* dotA -> %xmm15 */
	vaddpd	%ymm6, %ymm5, %ymm5
	vextractf128	$1, %ymm5, %xmm2
	vaddpd	%xmm2, %xmm5, %xmm5
	vhaddpd	%xmm5, %xmm5, %xmm5
	vaddsd	%xmm13, %xmm5, %xmm15

	/* dotB -> %xmm13   (%xmm13 tail already folded in above) */
	vaddpd	%ymm12, %ymm7, %ymm7
	vextractf128	$1, %ymm7, %xmm2
	vaddpd	%xmm2, %xmm7, %xmm7
	vhaddpd	%xmm7, %xmm7, %xmm7
	vaddsd	%xmm14, %xmm7, %xmm13

	/* -------- tmp[i] = alpha * dotA -------- */
	vmulsd	%xmm0, %xmm15, %xmm2
	vmovsd	%xmm2, (%rcx)

	/* -------- y[i] = tmp[i] + beta * dotB -------- */
	vmulsd	%xmm1, %xmm13, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9)

	addq	$8, %rcx
	addq	$8, %r9
	addq	%r10, %rsi
	addq	%r10, %rdx
	subq	$1, %rdi
	jne	.Lrow

.Ldone:
	vzeroupper
	ret

	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
