	.text
# ============================================================================
#  trmv  --  y = L * x   for lower-triangular L (row-major n x n)
#
#  Calling convention (System V AMD64):
#      rdi = n (long)          rsi = const double *L
#      rdx = const double *x   rcx = double *y
#
#  y[i] = sum_{j=0..i} L[i,j] * x[j]
#
#  Strategy per row i:
#    * Compute even and odd dot products in ymm0 / ymm1.
#    * For the tail (columns k..i) after the last full 8-wide chunk,
#      build a 4-lane mask with BLSR/BLSMSK and blend out the columns
#      above the diagonal (with another BLSR-derived mask) before
#      multiplying, to avoid reading x out of bounds or producing NaNs.
# ============================================================================

	.globl	trmv
	.type	trmv, @function
	.p2align	4
trmv:
	# r8  = i (current row)
	# r10 = &L[i,0]  (row pointer)
	# r11 = 8*n (row stride, bytes)
	# r13 = saved x base
	# r14 = saved y base
	# r15 = saved n

	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	testq	%rdi, %rdi
	jle	.Lret

	movq	%rdi, %r15			# r15 = n
	movq	%rdx, %r13			# r13 = x
	movq	%rcx, %r14			# r14 = y

	leaq	(%rdi,%rdi), %r11		# 2n
	leaq	(%r11,%r11), %r11		# 4n
	addq	%r11, %r11			# 8n  (row stride bytes)

	xorl	%r8d, %r8d			# i = 0

.Louter:
	# r10 = &L[i,0]
	movq	%r8, %rax
	imulq	%r15, %rax
	leaq	(%rsi, %rax, 8), %r10

	vpxor	%ymm0, %ymm0, %ymm0		# even accumulator
	vpxor	%ymm1, %ymm1, %ymm1		# odd accumulator

	xorl	%r12d, %r12d			# k = 0

.Lk8:
	leaq	8(%r12), %rax
	cmpq	%r8, %rax
	jg	.Lpartial			# k+8 > i -> partial chunk

	# ---- Full 8-wide chunk ----
	vmovupd	(%r10, %r12, 8), %ymm2
	vmovupd	(%r13, %r12, 8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3

	testq	$1, %r12
	jnz	1f
	vaddpd	%ymm3, %ymm0, %ymm0
	jmp	2f
1:	vaddpd	%ymm3, %ymm1, %ymm1
2:	addq	$8, %r12
	cmpq	%r15, %r12
	jl	.Lk8
	jmp	.Lreduce

.Lpartial:
	# ---- Partial chunk covering columns k..i (or nothing) ----
	# i - k >= i - i = 0 and < 8, so D = i - k in [0..7];
	# lane count = D + 1 in [1..8].
	testb	$1, %r12b
	jnz	1f
	vmovupd	(%r10, %r12, 8), %ymm2
	vmovupd	(%r13, %r12, 8), %ymm3
	jmp	2f
1:	vmovupd	(%r10, %r12, 8), %ymm3
	vmovupd	(%r13, %r12, 8), %ymm2
2:
	# mask with (i-k+1) low bits set -> columns <= i kept
	movl	$1, %eax
	movq	%r8, %rcx
	subq	%r12, %rcx
	addq	$1, %rcx			# rcx = i-k+1 in [1..8]
	shll	%cl, %eax			# eax = 1 << (i-k+1)
	subl	$1, %eax			# eax = (1<<(i-k+1)) - 1

	# widen into 4-lane mask (BLMSK trick)
	movl	%eax, %r9d
	subl	$1, %eax			# blmsk source
	movl	%eax, %r10d			# r10 used as scratch here
	bzhiq	%r9, %r10, %r10
	movq	%r10, -8(%rsp)			# spill 64-bit mask
	vmovq	-8(%rsp), %xmm4
	vpunpcklqdq %xmm4, %xmm4, %xmm4
	vinserti128 $1, %xmm4, %ymm4, %ymm4	# ymm4 = mask broadcast

	# zero out columns > i
	vandpd	%ymm4, %ymm2, %ymm2
	vmulpd	%ymm2, %ymm3, %ymm3

	testb	$1, %r12b
	jnz	1f
	vaddpd	%ymm3, %ymm0, %ymm0
	jmp	2f
1:	vaddpd	%ymm3, %ymm1, %ymm1
2:

.Lreduce:
	# ---- Horizontal sum of ymm0 + ymm1 -> y[i] ----
	vextractf128 $1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0
	vextractf128 $1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0

	vpermilpd $1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vpermilpd $2, %xmm0, %xmm1		# = vunpckhpd
	vaddsd	%xmm1, %xmm0, %xmm0

	vmovsd	%xmm0, (%r14, %r8, 8)

	incq	%r8
	cmpq	%r15, %r8
	jl	.Louter

.Lret:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret
	.size	trmv, .-trmv
