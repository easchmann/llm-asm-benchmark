/* void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A)
 *
 * System V AMD64:
 *   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *
 * Computes, for the lower triangle (j <= i) only:
 *   C[i*n+j] = beta * C[i*n+j] + alpha * dot(A row i, A row j, length m)
 *
 * The dot product (innermost k loop) is vectorized with AVX:
 * an 8-wide phase, a 4-wide phase, and a 0..3 element scalar tail.
 * Note: lanes accumulate k-sums in separate lanes, so floating-point
 * addition order differs from a strictly sequential k loop (last-bit
 * differences are possible); C is only ever written with scalar stores.
 *
 * Register use:
 *   rbp = i, rbx = j
 *   r12 = m*8 (A row stride), r13 = n*8 (C row stride)
 *   r14 = &A[i*m]  (A row i base), r15 = &C[i*n] (C row i base)
 *   r9  = &A[j*m]  (A row j base), r8  = k
 *   r10 = m & ~7, r11 = m & ~3
 *   xmm0 = alpha (invariant), xmm1 = beta (invariant)
 *   ymm2/ymm3 = accumulators, ymm4/ymm5 = load temps, xmm6 = scratch
 */

	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rsi, %r12
	shlq	$3, %r12		/* r12 = m*8 */
	movq	%rdi, %r13
	shlq	$3, %r13		/* r13 = n*8 */
	movq	%rsi, %r10
	andq	$-8, %r10		/* r10 = m & ~7 */
	movq	%rsi, %r11
	andq	$-4, %r11		/* r11 = m & ~3 */
	movq	%rcx, %r14		/* r14 = A row 0 base */
	movq	%rdx, %r15		/* r15 = C row 0 base */
	xorl	%ebp, %ebp		/* i = 0 */

.Louter:
	cmpl	%edi, %ebp		/* while (i < n) -- 64-bit cmp below */
	cmpq	%rdi, %rbp
	jge	.Ldone
	movq	%rcx, %r9		/* r9 = A row 0 base (reset per i) */
	xorl	%ebx, %ebx		/* j = 0 */

.Lmiddle:				/* do { ... } while (j <= i); j = 0..i */
	vxorpd	%ymm2, %ymm2, %ymm2	/* accumulator 0 */
	vxorpd	%ymm3, %ymm3, %ymm3	/* accumulator 1 */
	xorl	%r8d, %r8d		/* k = 0 */

	/* ---- 8-wide phase: k in [0, m & ~7) ---- */
.Lvec8:
	cmpq	%r10, %r8
	jge	.Lvec4_begin
	vmovupd	(%r14,%r8,8), %ymm4
	vmovupd	(%r9,%r8,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	vmovupd	32(%r14,%r8,8), %ymm4
	vmovupd	32(%r9,%r8,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	addq	$8, %r8
	jmp	.Lvec8

	/* ---- 4-wide phase: covers next 0 or 4 elements, k < m & ~3 ---- */
.Lvec4_begin:
	cmpq	%r11, %r8
	jge	.Lreduce
	vmovupd	(%r14,%r8,8), %ymm4
	vmovupd	(%r9,%r8,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	addq	$4, %r8

	/* ---- horizontal reduction: s = sum of the 8 lanes ---- */
.Lreduce:
	vaddpd	%ymm3, %ymm2, %ymm2	/* fold accumulator 1 into 0 */
	vextractf128 $1, %ymm2, %xmm3	/* high 128 bits */
	vaddpd	%xmm3, %xmm2, %xmm2	/* lane0 += lane2, lane1 += lane3 */
	vunpckhpd %xmm2, %xmm2, %xmm3	/* xmm3.low = xmm2.high */
	vaddsd	%xmm3, %xmm2, %xmm2	/* s = lane0 + lane1 in xmm2.low */

	/* ---- scalar tail: k in [m & ~3, m), 0..3 iterations ---- */
.Ltail:
	cmpq	%rsi, %r8
	jge	.Lcombine
	vmovsd	(%r14,%r8,8), %xmm4
	vmulsd	(%r9,%r8,8), %xmm4, %xmm4	/* A(i,k) * A(j,k) */
	vaddsd	%xmm4, %xmm2, %xmm2
	incq	%r8
	jmp	.Ltail

	/* ---- combine: C(i,j) = beta*C(i,j) + alpha*s ---- */
.Lcombine:
	vmulsd	%xmm0, %xmm2, %xmm2	/* alpha * s */
	vmovsd	(%r15,%rbx,8), %xmm6	/* C(i,j) */
	vmulsd	%xmm1, %xmm6, %xmm6	/* beta * C(i,j) */
	vaddsd	%xmm6, %xmm2, %xmm2	/* alpha*s + beta*C(i,j) */
	vmovsd	%xmm2, (%r15,%rbx,8)	/* scalar store: upper triangle safe */

	incq	%rbx
	addq	%r12, %r9		/* advance A row j base by m*8 */
	cmpq	%rbp, %rbx
	jle	.Lmiddle		/* while (j <= i) */

	incq	%rbp			/* i++ */
	addq	%r12, %r14		/* advance A row i base */
	addq	%r13, %r15		/* advance C row i base */
	jmp	.Louter

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	syrk, .-syrk

	.section .note.GNU-stack,"",@progbits
