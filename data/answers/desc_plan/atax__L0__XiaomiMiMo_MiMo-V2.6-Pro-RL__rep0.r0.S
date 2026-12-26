# ---------------------------------------------------------------
# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp);
#
# System V AMD64:  rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
# A is m x n, row-major: element (i, j) = A[i*n + j], all values are double.
#
# Implementation:
#   phase 0 : y[0..n-1] = 0
#   loop i  : tmp[i] = dot(row i, x)          (8-wide + 4-wide + scalar tail)
#             y     += row i * tmp[i]          (8-wide + 4-wide + scalar tail)
#
# Vector width: 4 doubles = 256 bits (AVX/AVX2 only, no AVX-512, no FMA).
# All loads/stores are unaligned forms; no read/write is ever made past the
# end of a row / of x / y / tmp.
#
# Registers that live across the inner loops (callee-saved, pushed at entry):
#   %rbx  = 8*n            (row stride in bytes)
#   %r12  = x
#   %r13  = y
#   %r14  = &tmp[i]        (advanced by 8 each iteration)
#   %r15  = &A[i][0]       (advanced by 8*n each iteration)
# Volatile registers (they hold data over the whole function, which is legal
# because the function never calls anything):
#   %rdi  = m              (outer loop counter, never touched in the body)
#   %rdx  = 8*(n & ~3)     (byte length of the 4-wide part)
#   %r9   = 8*(n & ~7)     (byte length of the 8-wide part)
#   %r11  = n & 3          (scalar tail count, 0..3)
#   %rax  = end pointer of the current vector loop
#   %r10  = A cursor, %rcx = x cursor, %r8 = y cursor, %rsi = scratch counter
#
# YMM registers (all caller-saved, nothing to save):
#   %ymm0,%ymm1 = dot accumulators,   %xmm2 = scalar tail dot accumulator
#   %ymm7       = broadcast of tmp[i], %ymm8,%ymm9 = rank-1 update
#   %ymm10      = zero (+0.0)
# ---------------------------------------------------------------

	.text
	.globl	atax
	.type	atax, @function

atax:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rcx,	%r12		# x
	movq	%r8,	%r13		# y
	movq	%r9,	%r14		# &tmp[0]    (cursor)
	movq	%rdx,	%r15		# &A[0][0]   (row cursor)
	movq	%rsi,	%rbx
	shlq	$3,	%rbx		# rbx = 8*n  = row stride in bytes

	movq	%rbx,	%rdx
	andq	$-32,	%rdx		# rdx = 8*(n & ~3) : bytes in the 4-wide part
	movq	%rdx,	%r9
	andq	$-64,	%r9		# r9  = 8*(n & ~7) : bytes in the 8-wide part
	movq	%rbx,	%r11
	shrq	$3,	%r11
	andq	$3,	%r11		# r11 = n & 3 = scalar tail count (0..3)
	# %rdi still = m  (outer loop counter)

# ---------------------------------------------------------------
# Phase 0:  y[0 .. n-1] = 0.0
# ---------------------------------------------------------------
	vxorpd	%ymm10, %ymm10, %ymm10		# +0.0

	leaq	(%r13,%rdx), %rax		# end of the 4-wide part of y
	movq	%r13,	%r10
	cmpq	%rax,	%r10
	jae	.Lzero4_done
	.p2align 4
.Lzero4:
	vmovupd	%ymm10, (%r10)
	addq	$32,	%r10
	cmpq	%rax,	%r10
	jb	.Lzero4
.Lzero4_done:
	testq	%r11,	%r11			# scalar tail (n & 3 elements)
	je	.Lzero1_done
	movq	%r11,	%rsi
.Lzero1:
	vmovsd	%xmm10, (%r10)			# 0.0
	addq	$8,	%r10
	decq	%rsi
	jne	.Lzero1
.Lzero1_done:

# ---------------------------------------------------------------
# Outer loop over the rows:  i = 0 .. m-1   (m >= 1)
# ---------------------------------------------------------------
	.p2align 4
.Louter:
	# -----------------------------------------------------------
	# Stage 1:  tmp[i] = sum_j A[i][j] * x[j]
	# -----------------------------------------------------------
	movq	%r15,	%r10			# A row cursor
	movq	%r12,	%rcx			# x cursor
	vxorpd	%ymm0,	%ymm0,	%ymm0
	vxorpd	%ymm1,	%ymm1,	%ymm1

	leaq	(%r15,%r9), %rax		# end of the 8-wide part
	cmpq	%rax,	%r10
	jae	.Ldot8_done
	.p2align 4
.Ldot8:					# 8 doubles per iteration
	vmovupd	(%r10),	%ymm4
	vmovupd	(%rcx),	%ymm5
	vmulpd	%ymm5,	%ymm4,	%ymm4
	vaddpd	%ymm4,	%ymm0,	%ymm0
	vmovupd	32(%r10), %ymm4
	vmovupd	32(%rcx), %ymm5
	vmulpd	%ymm5,	%ymm4,	%ymm4
	vaddpd	%ymm4,	%ymm1,	%ymm1
	addq	$64,	%r10
	addq	$64,	%rcx
	cmpq	%rax,	%r10
	jb	.Ldot8
.Ldot8_done:

	testq	$32,	%rbx			# (n & 4) ?  one extra 4-wide chunk
	je	.Ldot4_done
	vmovupd	(%r10),	%ymm4
	vmovupd	(%rcx),	%ymm5
	vmulpd	%ymm5,	%ymm4,	%ymm4
	vaddpd	%ymm4,	%ymm0,	%ymm0
	addq	$32,	%r10
	addq	$32,	%rcx
.Ldot4_done:

	vxorpd	%xmm2,	%xmm2,	%xmm2		# scalar tail accumulator
	testq	%r11,	%r11
	je	.Ldot1_done
	movq	%r11,	%rsi
.Ldot1:					# n & 3 elements
	vmovsd	(%r10),	%xmm4
	vmovsd	(%rcx),	%xmm5
	vmulsd	%xmm5,	%xmm4,	%xmm4
	vaddsd	%xmm4,	%xmm2,	%xmm2
	addq	$8,	%r10
	addq	$8,	%rcx
	decq	%rsi
	jne	.Ldot1
.Ldot1_done:

	# reduce the two 4-wide accumulators plus the scalar tail
	vaddpd	%ymm1,	%ymm0,	%ymm0
	vextractf128	$1, %ymm0, %xmm4
	vaddpd	%xmm4,	%xmm0,	%xmm0		# 2 doubles
	vunpckhpd	%xmm0, %xmm0, %xmm4
	vaddsd	%xmm4,	%xmm0,	%xmm0		# 1 double
	vaddsd	%xmm2,	%xmm0,	%xmm0		# + scalar tail
	vmovsd	%xmm0,	(%r14)			# tmp[i] = result
	vbroadcastsd	(%r14), %ymm7		# broadcast tmp[i]

	# -----------------------------------------------------------
	# Stage 2:  y[j] += A[i][j] * tmp[i]
	# -----------------------------------------------------------
	movq	%r15,	%r10			# A row cursor
	movq	%r13,	%r8			# y cursor
	leaq	(%r15,%r9), %rax		# end of the 8-wide part
	cmpq	%rax,	%r10
	jae	.Lacc8_done
	.p2align 4
.Lacc8:					# 8 doubles per iteration
	vmovupd	(%r10),	%ymm8
	vmovupd	(%r8),	%ymm9
	vmulpd	%ymm7,	%ymm8,	%ymm8
	vaddpd	%ymm8,	%ymm9,	%ymm9
	vmovupd	%ymm9,	(%r8)
	vmovupd	32(%r10), %ymm8
	vmovupd	32(%r8), %ymm9
	vmulpd	%ymm7,	%ymm8,	%ymm8
	vaddpd	%ymm8,	%ymm9,	%ymm9
	vmovupd	%ymm9,	32(%r8)
	addq	$64,	%r10
	addq	$64,	%r8
	cmpq	%rax,	%r10
	jb	.Lacc8
.Lacc8_done:

	testq	$32,	%rbx			# (n & 4) ?  one extra 4-wide chunk
	je	.Lacc4_done
	vmovupd	(%r10),	%ymm8
	vmovupd	(%r8),	%ymm9
	vmulpd	%ymm7,	%ymm8,	%ymm8
	vaddpd	%ymm8,	%ymm9,	%ymm9
	vmovupd	%ymm9,	(%r8)
	addq	$32,	%r10
	addq	$32,	%r8
.Lacc4_done:

	testq	%r11,	%r11			# scalar tail: n & 3 elements
	je	.Lacc1_done
	movq	%r11,	%rsi
.Lacc1:
	vmovsd	(%r10),	%xmm4
	vmovsd	(%r8),	%xmm5
	vmulsd	%xmm7,	%xmm4,	%xmm4
	vaddsd	%xmm4,	%xmm5,	%xmm5
	vmovsd	%xmm5,	(%r8)
	addq	$8,	%r10
	addq	$8,	%r8
	decq	%rsi
	jne	.Lacc1
.Lacc1_done:

	addq	%rbx,	%r15			# next row of A
	addq	$8,	%r14			# next tmp slot
	decq	%rdi
	jne	.Louter

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	atax, .-atax
	.section	.note.GNU-stack,"",@progbits
