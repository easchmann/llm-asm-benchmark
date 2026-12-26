/*
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A);
 *
 * System V AMD64 ABI:   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta,
 *                       rdx = C, rcx = A
 *
 * Semantics:
 *   for i = 0 .. n-1:
 *      for j = 0 .. i:   C[i][j] *= beta
 *      for k = 0 .. m-1, j = 0 .. i:
 *          C[i][j] += alpha * A[i][k] * A[j][k]
 *
 * which is equivalent to (and computed as):
 *
 *   C[i][j] = beta * C[i][j] + alpha * sum_{k<m} A[i][k] * A[j][k],
 *   only for j <= i (the upper triangle is never touched).
 *
 * The inner dot product is evaluated with four independent AVX
 * accumulators (16 doubles per iteration) and an unrolled scalar tail,
 * which keeps the per index (i,j) error at the level of the exact result.
 *
 * Register allocation (no calls are made, so scratch registers are free):
 *   rdx  = A base                    rbp = C row i start
 *   rbx  = A row i pointer           r8  = A row j pointer
 *   r9   = C[i][j] cursor
 *   r12  = m                         r13 = 8*m  (A row stride)
 *   r14  = 8*n  (C row stride)       r15 = remaining rows
 *   rsi  = i+1 (current row length)  r10 = j-loop counter
 *   r11  = k-loop counter            rax / rcx = cursors of the dot product
 *   xmm14 = alpha                    xmm15 = beta
 *   ymm12 = scalar tail accumulator of the dot product
 */

	.text
	.p2align 4
	.globl	syrk
	.type	syrk, @function

syrk:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* keep alpha / beta in scalar registers used throughout */
	vmovapd	%xmm0, %xmm14		/* alpha */
	vmovapd	%xmm1, %xmm15		/* beta  */

	/* base pointers */
	movq	%rdx, %rbp		/* rbp = C                */
	movq	%rcx, %rdx		/* rdx = A                */
	movq	%rdx, %rbx		/* rbx = A row i          */
	movq	%rdx, %r8		/* r8  = A row j          */

	/* constants */
	movq	%rsi, %r12		/* r12 = m                */
	movq	%rsi, %rax
	shlq	$3, %rax
	movq	%rax, %r13		/* r13 = 8*m (A row stride) */
	movq	%rdi, %rax
	shlq	$3, %rax
	movq	%rax, %r14		/* r14 = 8*n (C row stride) */
	movq	%rdi, %r15		/* r15 = n (rows left)    */
	movq	$1, %rsi		/* rsi = i+1 (row length) */

	testq	%r15, %r15
	jz	.Ldone

	/* ---------------- rows ---------------- */
.Lrow:
	movq	%rbp, %r9		/* r9 = &C[i][0]          */
	movq	%rdx, %r8		/* r8 = &A[0][0]          */
	movq	%rsi, %r10		/* r10 = j count = i+1    */

	/* ------------- j = 0 .. i ------------- */
.Lj:
	movq	%rbx, %rax		/* &A[i][0] */
	movq	%r8,  %rcx		/* &A[j][0] */
	movq	%r12, %r11		/* k counter = m */

	vpxor	%ymm0, %ymm0, %ymm0	/* four accumulators      */
	vpxor	%ymm1, %ymm1, %ymm1
	vpxor	%ymm2, %ymm2, %ymm2
	vpxor	%ymm3, %ymm3, %ymm3
	vpxor	%ymm12, %ymm12, %ymm12	/* scalar tail acc        */

	cmpq	$16, %r11
	jb	.Ltail

	/* --------- 16 doubles per step --------- */
.Lk16:
	vmovupd	(%rax), %ymm4
	vmovupd	32(%rax), %ymm5
	vmovupd	64(%rax), %ymm6
	vmovupd	96(%rax), %ymm7
	vmovupd	(%rcx), %ymm8
	vmovupd	32(%rcx), %ymm9
	vmovupd	64(%rcx), %ymm10
	vmovupd	96(%rcx), %ymm11

	vmulpd	%ymm8,  %ymm4, %ymm4
	vmulpd	%ymm9,  %ymm5, %ymm5
	vmulpd	%ymm10, %ymm6, %ymm6
	vmulpd	%ymm11, %ymm7, %ymm7

	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3

	addq	$128, %rax
	addq	$128, %rcx
	subq	$16, %r11
	cmpq	$16, %r11
	jae	.Lk16

	/* ------------ leftover of k ------------ */
.Ltail:
	testq	%r11, %r11
	jz	.Lreduce

.Lk1:
	vmovsd	(%rax), %xmm4
	vmulsd	(%rcx), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm12, %xmm12
	addq	$8, %rax
	addq	$8, %rcx
	decq	%r11
	jnz	.Lk1

	/* --------- horizontal accumulate -------- */
.Lreduce:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm4
	vaddpd	%xmm4, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0	/* low lane = the dot product */
	vaddsd	%xmm12, %xmm0, %xmm0

	/* C[i][j] = beta*C[i][j] + alpha*dot  */
	vmulsd	%xmm14, %xmm0, %xmm0	/* alpha * dot          */
	vmulsd	%xmm15, (%r9), %xmm4	/* beta  * C[i][j]      */
	vaddsd	%xmm4, %xmm0, %xmm0
	vmovsd	%xmm0, (%r9)

	/* advance to the next column of this row */
	addq	$8, %r9			/* C[i][j+1]            */
	addq	%r13, %r8		/* A row j+1            */
	decq	%r10
	jnz	.Lj

	/* ------------- next row i ------------- */
	addq	%r13, %rbx		/* A row i+1            */
	addq	%r14, %rbp		/* C row i+1            */
	incq	%rsi			/* row length i+2       */
	decq	%r15
	jnz	.Lrow

.Ldone:
	vzeroupper

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	syrk, .-syrk

	.section	.note.GNU-stack,"",@progbits
