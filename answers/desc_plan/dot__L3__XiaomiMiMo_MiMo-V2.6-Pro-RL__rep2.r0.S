/* dot: double dot(long n, const double *x, const double *y)
 *
 * Vectorized dot product (AVX, 256-bit packed doubles), System V AMD64 ABI.
 *   %rdi = n (>= 1, runtime value), %rsi = x, %rdx = y
 *   returns the sum of x[i]*y[i] for i = 0 .. n-1 in %xmm0
 *
 * Layout of the work:
 *   - main loop: 8 double-terms per iteration (two independent ymm accumulators)
 *   - one (possibly zero) 4-wide vector cleanup
 *   - scalar tail of n&3 terms accumulated in %xmm8
 *   - horizontal reduction of the three accumulators into %xmm0
 *
 * No stack, no callee-saved registers, no function calls -> no prologue/epilogue.
 */

	.text
	.globl	dot
	.type	dot, @function
dot:
	/* ---- setup ------------------------------------------------------- */
	vpxor	%xmm8, %xmm8, %xmm8		# scalar tail accumulator = 0.0
	vpxor	%ymm0, %ymm0, %ymm0		# vector accumulator A     = 0.0
	vpxor	%ymm1, %ymm1, %ymm1		# vector accumulator B     = 0.0
	xorl	%ecx, %ecx			# i = 0 (whole 64-bit reg zeroed)
	movq	%rdi, %r8
	andq	$-8, %r8			# N8 = n & ~7  (elements)

	/* ---- main vector loop: 8 doubles (64 bytes) per iteration -------- */
	.p2align 4
1:
	cmpq	%r8, %rcx			# i < N8 ?
	jae	2f				# (i and N8 are multiples of 8)
	vmovupd	(%rsi,%rcx,8), %ymm2		# x[i .. i+3]
	vmovupd	(%rdx,%rcx,8), %ymm3		# y[i .. i+3]
	vmulpd	%ymm3, %ymm2, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0		# accumulate into A
	vmovupd	32(%rsi,%rcx,8), %ymm5		# x[i+4 .. i+7]
	vmovupd	32(%rdx,%rcx,8), %ymm6		# y[i+4 .. i+7]
	vmulpd	%ymm6, %ymm5, %ymm7
	vaddpd	%ymm7, %ymm1, %ymm1		# accumulate into B
	addq	$8, %rcx			# i += 8
	jmp	1b

2:
	/* ---- optional 4-wide cleanup (only if leftover >= 4) ------------- */
	movq	%rdi, %r9
	subq	%rcx, %r9			# leftover = n - i  (0 .. 7)
	cmpq	$4, %r9
	jb	3f
	vmovupd	(%rsi,%rcx,8), %ymm2		# x[i .. i+3]
	vmovupd	(%rdx,%rcx,8), %ymm3		# y[i .. i+3]
	vmulpd	%ymm3, %ymm2, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0		# accumulate into A
	addq	$4, %rcx

3:
	/* ---- scalar tail: 0 .. 3 remaining terms into %xmm8 -------------- */
	cmpq	%rdi, %rcx
	jae	4f
5:
	vmovsd	(%rsi,%rcx,8), %xmm2		# x[i]
	vmovsd	(%rdx,%rcx,8), %xmm3		# y[i]
	vmulsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm8, %xmm8		# never add into ymm0/ymm1
	addq	$1, %rcx
	cmpq	%rdi, %rcx
	jb	5b

4:
	/* ---- horizontal reduction ---------------------------------------- */
	# S0 = sum of lanes(%ymm0)
	vextractf128	$1, %ymm0, %xmm2	# high 128 bits
	vaddpd	%xmm2, %xmm0, %xmm2		# fold high half into low half
	vpermilpd	$1, %xmm2, %xmm3	# swap lanes: lane0 = old high
	vaddsd	%xmm3, %xmm2, %xmm0		# xmm0 = S0
	# S1 = sum of lanes(%ymm1)
	vextractf128	$1, %ymm1, %xmm2
	vaddpd	%xmm2, %ymm1, %xmm2		# (xmm form, upper half is zeroed)
	vpermilpd	$1, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm1		# xmm1 = S1
	# total = S0 + S1 + scalar tail sum
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm8, %xmm0, %xmm0

	vzeroupper
	ret
	.size	dot, .-dot

	.section .note.GNU-stack,"",@progbits
