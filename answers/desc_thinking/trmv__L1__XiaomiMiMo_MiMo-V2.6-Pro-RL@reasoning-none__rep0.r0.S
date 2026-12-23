/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 * Computes, with L stored row-major as an n x n matrix whose lower triangle
 * (inclusive of the diagonal) is meaningful:
 *
 *     y[i] = sum_{j=0..i} L[i*n + j] * x[j].
 *
 * Method
 * ------
 * For each row i the sum is split into
 *   - a vectorised part over the first (i & ~3) columns, using an AVX
 *     4-lane accumulator and unaligned (vmovupd) loads from x[0..] and
 *     L[i*n + 0..];
 *   - a scalar tail covering the remaining (i & 3) columns plus the
 *     diagonal term, using vmulsd/vaddsd.
 *
 * Only %rbx is used as a callee-saved GP register.  All SIMD registers are
 * caller-saved.  No external calls, no AVX-512.
 */

	.text
	.globl	trmv
	.p2align	4
trmv:
	/* System V AMD64:
	 *   %rdi = n, %rsi = L, %rdx = x, %rcx = y                       */
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	andq	$-32, %rsp
	vzeroupper

	movq	%rdi, %rbx		/* %rbx = n (callee-saved)        */
	movq	%rsi, %r8		/* %r8  = L                       */
	movq	%rdx, %r9		/* %r9  = x                       */
	movq	%rcx, %r10		/* %r10 = y                       */

	xorq	%rax, %rax		/* i = 0                          */

.Lrow:
	cmpq	%rbx, %rax
	jge	.Ldone

	/* %r11 = &L[i*n] (start of row i)                              */
	movq	%rax, %r11
	imulq	%rbx, %r11
	leaq	(%r8,%r11,8), %r11

	/* %rsi = i & ~3  -- number of columns handled by SIMD          */
	movq	%rax, %rsi
	andq	$-4, %rsi

	/* 4-lane vector accumulator                                    */
	vpxor	%xmm0, %xmm0, %xmm0

	/* vector loop over j = 0, 4, 8, ... < %rsi                     */
	xorq	%rdx, %rdx
.Lvec:
	cmpq	%rsi, %rdx
	jae	.Lvecend
	vmovupd	(%r9,%rdx,8), %ymm1		/* x[j..j+3]          */
	vmulpd	(%r11,%rdx,8), %ymm1, %ymm1	/* * L[i][j..j+3]     */
	vaddpd	%ymm1, %ymm0, %ymm0		/* accumulate         */
	addq	$4, %rdx
	jmp	.Lvec

.Lvecend:
	/* horizontal reduction of %ymm0 -> %xmm0 lane 0                */
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0	/* lane 0 = total               */

	/* scalar tail: j = %rsi .. %rax (includes diagonal j == i)     */
.Lscal:
	cmpq	%rax, %rdx
	ja	.Lstore
	vmovsd	(%r9,%rdx,8), %xmm1		/* x[j]               */
	vmulsd	(%r11,%rdx,8), %xmm1, %xmm1	/* * L[i][j]          */
	vaddsd	%xmm1, %xmm0, %xmm0		/* accumulate         */
	incq	%rdx
	jmp	.Lscal

.Lstore:
	vmovsd	%xmm0, (%r10,%rax,8)		/* y[i] = ...         */

	incq	%rax
	jmp	.Lrow

.Ldone:
	leaq	-8(%rbp), %rsp
	popq	%rbx
	popq	%rbp
	vzeroupper
	ret

	.section	.note.GNU-stack,"",@progbits
