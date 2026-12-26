/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * System V AMD64 ABI:
 *   rdi = n, xmm0 = alpha, xmm1 = beta,
 *   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
 *
 * A and B are row-major n x n, tmp/x/y have n elements.
 * tmp is scratch (final contents not checked), y is output only.
 *
 * Implementation: for every row, accumulate
 *   sumA = sum_j A[i][j]*x[j]   (in ymm2)
 *   sumB = sum_j B[i][j]*x[j]   (in ymm3)
 * over 4 columns at a time with AVX (unaligned loads), then finish the
 * remaining columns scalar-wise, store tmp[i] = sumA and
 * y[i] = alpha*sumA + beta*sumB.  Only caller-saved registers are used.
 */

	.text
	.globl gesummv
	.type gesummv, @function
	.p2align 4
gesummv:
	testq	%rdi, %rdi		# n <= 0 -> nothing to do (n >= 1 anyway)
	jle	.Lreturn

	movq	%rdi, %r10		# rows still to process
	movq	%rdi, %rax
	andq	$-4, %rax		# vectorized column limit (n & ~3)

	.p2align 4
.Lrow:
	vxorpd	%ymm2, %ymm2, %ymm2	# sumA vector accumulators
	vxorpd	%ymm3, %ymm3, %ymm3	# sumB vector accumulators

	testq	%rax, %rax		# no full 4-column block?
	je	.Lreduce

	xorl	%r11d, %r11d		# j = 0

	.p2align 4
.Lvec:
	vmovupd	(%r8,%r11,8), %ymm4	# x[j..j+3]
	vmovupd	(%rsi,%r11,8), %ymm5	# A[i][j..j+3]
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2
	vmovupd	(%rdx,%r11,8), %ymm5	# B[i][j..j+3]
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3
	addq	$4, %r11
	cmpq	%rax, %r11
	jb	.Lvec

	.p2align 4
.Lreduce:
	# sumA: ymm2 -> xmm2 (both lanes hold the total)
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vpermilpd	$1, %xmm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	# sumB: ymm3 -> xmm3
	vextractf128	$1, %ymm3, %xmm4
	vaddpd	%xmm4, %xmm3, %xmm3
	vpermilpd	$1, %xmm3, %xmm4
	vaddpd	%xmm4, %xmm3, %xmm3

	movq	%rax, %r11		# j = n & ~3
	cmpq	%rdi, %r11
	jae	.Lrowend		# no scalar tail

	.p2align 4
.Lscalar:
	vmovsd	(%rsi,%r11,8), %xmm4	# A[i][j]
	vmovsd	(%rdx,%r11,8), %xmm5	# B[i][j]
	vmulsd	(%r8,%r11,8), %xmm4, %xmm4
	vmulsd	(%r8,%r11,8), %xmm5, %xmm5
	vaddsd	%xmm4, %xmm2, %xmm2	# sumA
	vaddsd	%xmm5, %xmm3, %xmm3	# sumB
	addq	$1, %r11
	cmpq	%rdi, %r11
	jb	.Lscalar

.Lrowend:
	vmovsd	%xmm2, (%rcx)		# tmp[i] = sumA
	vmulsd	%xmm0, %xmm2, %xmm2	# alpha * tmp[i]
	vmulsd	%xmm1, %xmm3, %xmm3	# beta  * sumB
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9)		# y[i]

	addq	$8, %rcx		# next tmp element
	addq	$8, %r9			# next y element
	leaq	(%rsi,%rdi,8), %rsi	# next row of A (row stride 8*n)
	leaq	(%rdx,%rdi,8), %rdx	# next row of B
	decq	%r10
	jnz	.Lrow

	vzeroupper
.Lreturn:
	ret

	.size gesummv, .-gesummv

	.section .note.GNU-stack,"",@progbits
