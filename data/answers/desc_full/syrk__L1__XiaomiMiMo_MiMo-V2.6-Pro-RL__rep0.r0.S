/*
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A);
 *
 * System V AMD64 calling convention:
 *     rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *
 * C is an n x n row-major matrix, A is an n x m row-major matrix.
 * Only the lower triangle of C (j <= i) is updated:
 *
 *     C[i][j] = beta * C[i][j] + alpha * sum_{k=0..m-1} A[i][k]*A[j][k]
 *
 * The inner dot product is evaluated with 256-bit AVX (4 doubles per
 * vector), 16 doubles at a time using four independent accumulation
 * registers, a 4-wide cleanup loop and a scalar tail.  Only AVX1
 * instructions are used (no AVX2/AVX-512, no FMA) and no other function
 * is called.
 */

	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	/* keep the callee-saved registers we use */
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r15		/* r15 = n (unchanged)      */
	movq	%rsi, %r14		/* r14 = m (unchanged)      */
	movq	%rdx, %r13		/* r13 = C base             */
	movq	%rcx, %r12		/* r12 = A base             */
					/* xmm0 = alpha, xmm1 = beta (never clobbered) */

	xorq	%rdi, %rdi		/* rdi = i = 0              */
	movq	%r12, %r8		/* r8  = &A[i][0]           */
	movq	%r13, %r11		/* r11 = &C[i][0]           */

	/* ---------- for (i = 0; i < n; ++i) ---------- */
.Li_loop:
	xorq	%rsi, %rsi		/* rsi = j = 0              */
	movq	%r12, %rbx		/* rbx = &A[j][0]           */

	/* ---------- for (j = 0; j <= i; ++j) ---------- */
.Lj_loop:
	/*
	 * dot = sum_k A[i][k] * A[j][k]
	 *   rcx = pointer to A[i][k], rdx = pointer to A[j][k], r10 = count
	 *   ymm2..ymm5 = 4 vector accumulators, xmm10 = scalar tail accumulator
	 */
	movq	%r8, %rcx
	movq	%rbx, %rdx
	movq	%r14, %r10

	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%ymm5, %ymm5, %ymm5
	vxorpd	%xmm10, %xmm10, %xmm10

	cmpq	$16, %r10
	jl	.Ldot4

	/* 16 doubles per iteration, 4 independent accumulators */
.Ldot16:
	vmovupd	(%rcx), %ymm6
	vmovupd	(%rdx), %ymm7
	vmulpd	%ymm6, %ymm7, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2

	vmovupd	32(%rcx), %ymm6
	vmovupd	32(%rdx), %ymm7
	vmulpd	%ymm6, %ymm7, %ymm6
	vaddpd	%ymm6, %ymm3, %ymm3

	vmovupd	64(%rcx), %ymm6
	vmovupd	64(%rdx), %ymm7
	vmulpd	%ymm6, %ymm7, %ymm6
	vaddpd	%ymm6, %ymm4, %ymm4

	vmovupd	96(%rcx), %ymm6
	vmovupd	96(%rdx), %ymm7
	vmulpd	%ymm6, %ymm7, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm5

	addq	$128, %rcx
	addq	$128, %rdx
	subq	$16, %r10
	cmpq	$16, %r10
	jge	.Ldot16

	/* 4 doubles per iteration */
.Ldot4:
	cmpq	$4, %r10
	jl	.Ldot1
	vmovupd	(%rcx), %ymm6
	vmovupd	(%rdx), %ymm7
	vmulpd	%ymm6, %ymm7, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2
	addq	$32, %rcx
	addq	$32, %rdx
	subq	$4, %r10
	jmp	.Ldot4

	/* scalar tail (1..3 elements) */
.Ldot1:
	testq	%r10, %r10
	jz	.Ldot_done
	vmovsd	(%rcx), %xmm6
	vmulsd	(%rdx), %xmm6, %xmm6
	vaddsd	%xmm6, %xmm10, %xmm10
	addq	$8, %rcx
	addq	$8, %rdx
	decq	%r10
	jmp	.Ldot1

	/* horizontal reduction -> xmm2 */
.Ldot_done:
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm10, %xmm2, %xmm2	/* total dot product */

	/* C[i][j] = beta * C[i][j] + alpha * dot */
	leaq	(%r11, %rsi, 8), %r10	/* r10 = &C[i][j]          */
	vmulsd	%xmm0, %xmm2, %xmm2	/* alpha * dot             */
	vmovsd	(%r10), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3	/* beta * C[i][j]          */
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r10)

	/* --- next j: j <= i --- */
	incq	%rsi
	leaq	(%rbx, %r14, 8), %rbx	/* rbx = &A[j][0] for next j */
	cmpq	%rsi, %rdi		/* i - j                   */
	jge	.Lj_loop

	/* --- next i: i < n --- */
	incq	%rdi
	leaq	(%r8, %r14, 8), %r8	/* r8  += m (row of A)     */
	leaq	(%r11, %r15, 8), %r11	/* r11 += n (row of C)     */
	cmpq	%rdi, %r15		/* n - i                   */
	jg	.Li_loop

	vzeroupper

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	syrk, .-syrk

	.section	.note.GNU-stack,"",@progbits
