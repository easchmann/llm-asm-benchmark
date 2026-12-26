	.text
# ============================================================================
#  trmv  --  y = L * x   for lower-triangular L (row-major n x n)
#
#  Calling convention (System V AMD64):
#      rdi = n (long)          rsi = const double *L
#      rdx = const double *x   rcx = double *y
#
#  Exit code quality: hand-tuned inner loop using AVX2 loads and
#  mask-AND on vectors; rows are processed in order and y[i] is written
#  as soon as its row is complete, so we can stream without storing
#  partial sums anywhere but registers.
# ============================================================================

	.globl	trmv
	.type	trmv, @function
	.p2align	4
trmv:
	# Registers we rely on:
	#   r8  = i (current row)
	#   r10 = &L[i,0]  (row pointer)
	#   r11 = 8*n (row stride, bytes)
	#   r12 = stride (used as scratch in inner)
	#   r13 = saved x base
	#   r14 = saved y base
	#   r15 = saved n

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

	# vector accumulators: ymm0, ymm1 (even/odd) ; scalar not needed.
	vpxor	%ymm0, %ymm0, %ymm0
	vpxor	%ymm1, %ymm1, %ymm1

	xorl	%r12d, %r12d			# k = 0

.Lk8:
	movq	%r12, %rax
	addq	$8, %rax
	cmpq	%r8, %rax
	jg	.Lpartial			# k+8 > i  -> need columns > i zeroed

	# ---- Full chunk (k+8 <= i) ----
	vmovupd	(%r10, %r12, 8), %ymm2
	vmovupd	(%r13, %r12, 8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	testb	$1, %r12b
	jnz	1f
	vaddpd	%ymm3, %ymm0, %ymm0
	jmp	2f
1:	vaddpd	%ymm3, %ymm1, %ymm1
2:	addq	$8, %r12
	cmpq	%r15, %r12
	jl	.Lk8
	jmp	.Lreduce

.Lpartial:
	# ---- Partial chunk (k..i only) ----
	# D = i - k  in [0..7];  mask = (1ULL << (D+1)) - 1
	movq	%r8, %rax
	subq	%r12, %rax			# D
	incq	%rax				# D+1 in [1..8]
	movq	$1, %rcx
	shlq	%cl, %rcx			# 1 << (D+1)
	decq	%rcx				# mask
	# Broadcast the 8-byte mask to all 4 qword lanes of ymm4
	movq	%rcx, -8(%rsp)			# spill
	vmovq	-8(%rsp), %xmm4
	vpunpcklqdq %xmm4, %xmm4, %xmm4
	vinserti128 $1, %xmm4, %ymm4, %ymm4

	vmovupd	(%r10, %r12, 8), %ymm2
	vmovupd	(%r13, %r12, 8), %ymm3
	vandpd	%ymm4, %ymm2, %ymm2		# zero L entries above diagonal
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
	vaddpd	%xmm2, %xmm0, %xmm0		# 4 doubles
	vextractf128 $1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0		# 4 doubles (0..3)

	vpermilpd $1, %xmm0, %xmm1		# 1,0
	vaddsd	%xmm1, %xmm0, %xmm0		# s = a0+a1
	vextractpd $1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0		# total sum in low xmm0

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
