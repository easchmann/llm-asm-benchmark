/*
 * gesummv(n, alpha, beta, A, B, tmp, x, y)
 *
 *   y[i] = alpha * (sum_j A[i,j]*x[j]) + beta * (sum_j B[i,j]*x[j])
 *
 * Matrices A and B are n x n, row-major.  Arrays do not overlap.
 * System V AMD64 ABI, x86-64, GAS / AT&T syntax.  AVX (256-bit) only,
 * no FMA, no AVX-512, no function calls.
 *
 * Register map:
 *   rdi  = n  (kept for the whole function)
 *   xmm0 = alpha, xmm1 = beta   (kept untouched)
 *   rsi  = marching pointer into A
 *   rdx  = marching pointer into B
 *   rcx  = marching pointer into tmp
 *   r8   = base pointer of x
 *   r9   = marching pointer into y
 *   r10  = outer (row) counter
 *   r11  = inner loop counter
 *   rax  = marching pointer into x for the current dot product
 *
 * Dot product of one row is split into
 *   floor(n/16) iterations of 16 doubles (4 accumulators ymm10..ymm13),
 *   floor((n&15)/4) iterations of 4 doubles,
 *   n&3 scalar doubles.
 * All loads/stores are unaligned forms; no load ever crosses the end of
 * a row or of x.
 */

	.text
	.globl gesummv
	.p2align 4
	.type gesummv, @function
gesummv:
	testq	%rdi, %rdi
	jle	.Ldone

	movq	%rdi, %r10			/* rows remaining */

	.p2align 4
.Lrow:
	/* ============ row of A dotted with x  ->  sA = tmp[i] = xmm15 ==== */
	movq	%r8, %rax			/* x pointer = x */
	vxorpd	%ymm10, %ymm10, %ymm10
	vxorpd	%ymm11, %ymm11, %ymm11
	vxorpd	%ymm12, %ymm12, %ymm12
	vxorpd	%ymm13, %ymm13, %ymm13
	vxorpd	%xmm14, %xmm14, %xmm14

	movq	%rdi, %r11
	shrq	$4, %r11
	testq	%r11, %r11
	je	.La4

	.p2align 4
.La16:
	vmovupd	(%rsi), %ymm2
	vmovupd	32(%rsi), %ymm3
	vmovupd	64(%rsi), %ymm4
	vmovupd	96(%rsi), %ymm5
	vmovupd	(%rax), %ymm6
	vmovupd	32(%rax), %ymm7
	vmovupd	64(%rax), %ymm8
	vmovupd	96(%rax), %ymm9
	vmulpd	%ymm6, %ymm2, %ymm2
	vmulpd	%ymm7, %ymm3, %ymm3
	vmulpd	%ymm8, %ymm4, %ymm4
	vmulpd	%ymm9, %ymm5, %ymm5
	vaddpd	%ymm2, %ymm10, %ymm10
	vaddpd	%ymm3, %ymm11, %ymm11
	vaddpd	%ymm4, %ymm12, %ymm12
	vaddpd	%ymm5, %ymm13, %ymm13
	addq	$128, %rsi
	addq	$128, %rax
	decq	%r11
	jnz	.La16

.La4:
	movq	%rdi, %r11
	andq	$15, %r11
	shrq	$2, %r11
	testq	%r11, %r11
	je	.Lascalar

	.p2align 4
.La4loop:
	vmovupd	(%rsi), %ymm2
	vmovupd	(%rax), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm10, %ymm10
	addq	$32, %rsi
	addq	$32, %rax
	decq	%r11
	jnz	.La4loop

.Lascalar:
	movq	%rdi, %r11
	andq	$3, %r11
	testq	%r11, %r11
	je	.Lareduce

	.p2align 4
.Lascalarloop:
	vmovsd	(%rsi), %xmm2
	vmovsd	(%rax), %xmm3
	vmulsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm14, %xmm14
	addq	$8, %rsi
	addq	$8, %rax
	decq	%r11
	jnz	.Lascalarloop

.Lareduce:
	vaddpd	%ymm11, %ymm10, %ymm10
	vaddpd	%ymm13, %ymm12, %ymm12
	vaddpd	%ymm12, %ymm10, %ymm10
	vextractf128	$1, %ymm10, %xmm11
	vaddpd	%xmm11, %xmm10, %xmm10
	vshufpd	$1, %xmm10, %xmm10, %xmm11
	vaddsd	%xmm11, %xmm10, %xmm10
	vaddsd	%xmm14, %xmm10, %xmm15		/* xmm15 = sA */
	vmovsd	%xmm15, (%rcx)			/* tmp[i] = sA (scratch) */

	/* ============ row of B dotted with x  ->  sB = xmm2 =========== */
	movq	%r8, %rax			/* x pointer = x */
	vxorpd	%ymm10, %ymm10, %ymm10
	vxorpd	%ymm11, %ymm11, %ymm11
	vxorpd	%ymm12, %ymm12, %ymm12
	vxorpd	%ymm13, %ymm13, %ymm13
	vxorpd	%xmm14, %xmm14, %xmm14

	movq	%rdi, %r11
	shrq	$4, %r11
	testq	%r11, %r11
	je	.Lb4

	.p2align 4
.Lb16:
	vmovupd	(%rdx), %ymm2
	vmovupd	32(%rdx), %ymm3
	vmovupd	64(%rdx), %ymm4
	vmovupd	96(%rdx), %ymm5
	vmovupd	(%rax), %ymm6
	vmovupd	32(%rax), %ymm7
	vmovupd	64(%rax), %ymm8
	vmovupd	96(%rax), %ymm9
	vmulpd	%ymm6, %ymm2, %ymm2
	vmulpd	%ymm7, %ymm3, %ymm3
	vmulpd	%ymm8, %ymm4, %ymm4
	vmulpd	%ymm9, %ymm5, %ymm5
	vaddpd	%ymm2, %ymm10, %ymm10
	vaddpd	%ymm3, %ymm11, %ymm11
	vaddpd	%ymm4, %ymm12, %ymm12
	vaddpd	%ymm5, %ymm13, %ymm13
	addq	$128, %rdx
	addq	$128, %rax
	decq	%r11
	jnz	.Lb16

.Lb4:
	movq	%rdi, %r11
	andq	$15, %r11
	shrq	$2, %r11
	testq	%r11, %r11
	je	.Lbscalar

	.p2align 4
.Lb4loop:
	vmovupd	(%rdx), %ymm2
	vmovupd	(%rax), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm10, %ymm10
	addq	$32, %rdx
	addq	$32, %rax
	decq	%r11
	jnz	.Lb4loop

.Lbscalar:
	movq	%rdi, %r11
	andq	$3, %r11
	testq	%r11, %r11
	je	.Lbreduce

	.p2align 4
.Lbscalarloop:
	vmovsd	(%rdx), %xmm2
	vmovsd	(%rax), %xmm3
	vmulsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm14, %xmm14
	addq	$8, %rdx
	addq	$8, %rax
	decq	%r11
	jnz	.Lbscalarloop

.Lbreduce:
	vaddpd	%ymm11, %ymm10, %ymm10
	vaddpd	%ymm13, %ymm12, %ymm12
	vaddpd	%ymm12, %ymm10, %ymm10
	vextractf128	$1, %ymm10, %xmm11
	vaddpd	%xmm11, %xmm10, %xmm10
	vshufpd	$1, %xmm10, %xmm10, %xmm11
	vaddsd	%xmm11, %xmm10, %xmm10
	vaddsd	%xmm14, %xmm10, %xmm2		/* xmm2 = sB */

	/* ============ y[i] = alpha * sA + beta * sB ================== */
	vmulsd	%xmm0, %xmm15, %xmm3		/* alpha * sA */
	vmulsd	%xmm1, %xmm2, %xmm2		/* beta  * sB */
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r9)

	addq	$8, %rcx			/* tmp[i]  -> tmp[i+1] */
	addq	$8, %r9				/* y[i]    -> y[i+1]   */
	decq	%r10
	jnz	.Lrow

.Ldone:
	vzeroupper
	ret
	.size gesummv, .-gesummv

	.section .note.GNU-stack,"",@progbits
