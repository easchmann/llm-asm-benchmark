	.text
	.globl	trmv
	.type	trmv, @function
/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *   rdi = n, rsi = L, rdx = x, rcx = y
 *   r8  = i, r9 = j
 *   r10 = i + 1 (entries used in row i)
 *   r11 = r10 & -4 (vectorized column bound)
 *   rsi advances to the next row of L each iteration (8*n bytes)
 */
trmv:
	xorl	%r8d, %r8d			# i = 0

.Lrow:
	leaq	1(%r8), %r10			# r10 = i + 1
	movq	%r10, %r11
	andq	$-4, %r11			# r11 = (i + 1) & ~3

	vxorpd	%ymm0, %ymm0, %ymm0		# 4-lane accumulator
	xorl	%r9d, %r9d			# j = 0

# Vector part: sum L[i][j..j+3] * x[j..j+3] for j < r11
.Lvec:
	cmpq	%r11, %r9
	jae	.Lvecdone
	vmovupd	(%rsi,%r9,8), %ymm1
	vmulpd	(%rdx,%r9,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r9
	jmp	.Lvec
.Lvecdone:

# Horizontal reduction of ymm0 into scalar xmm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

# Scalar tail: columns r11 .. i (j < i + 1)
.Lscalar:
	cmpq	%r10, %r9
	jae	.Lstore
	vmovsd	(%rsi,%r9,8), %xmm1
	vmulsd	(%rdx,%r9,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r9
	jmp	.Lscalar
.Lstore:

	vmovsd	%xmm0, (%rcx,%r8,8)		# y[i] = sum
	leaq	(%rsi,%rdi,8), %rsi		# advance to next row of L
	incq	%r8
	cmpq	%rdi, %r8
	jb	.Lrow

	vzeroupper
	ret
	.size	trmv, .-trmv
	.section	.note.GNU-stack,"",@progbits
