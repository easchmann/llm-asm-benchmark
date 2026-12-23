/*
 * double dot(long n, const double *x, const double *y);
 *
 * System V AMD64 ABI:  %rdi = n, %rsi = x, %rdx = y, result in %xmm0.
 *
 * Algorithm:
 *   - Vector loop: consume 8 doubles per iteration (two 4-wide AVX chunks),
 *     using two independent 256-bit accumulators to break the dependency chain.
 *   - Tail loop: scalar (SSE/AVX scalar VEX form) processing of the remaining
 *     (n & 7) elements that were not covered by the vector loop.
 *   - Reduce the 8 accumulator lanes to a single scalar and add the tail.
 *
 * All loads are deliberately unaligned variants; no alignment is assumed and
 * no read ever goes past x[n-1] / y[n-1].  No AVX-512, no FMA, no calls.
 */

	.text
	.globl	dot
	.type	dot, @function
dot:
	# --- derive the two loop bounds ---------------------------------
	movq	%rdi, %rcx
	shrq	$3, %rcx		# %rcx = blocks  = n >> 3
	movq	%rdi, %r8
	andq	$7, %r8			# %r8  = tailLen = n & 7

	# --- zero the vector accumulators ------------------------------
	vxorps	%ymm0, %ymm0, %ymm0	# acc A: elements 8k+0 .. 8k+3
	vxorps	%ymm1, %ymm1, %ymm1	# acc B: elements 8k+4 .. 8k+7

	testq	%rcx, %rcx
	je	.Lreduce		# n < 8: nothing for the vector loop

	# --- vector loop: 8 doubles (64 bytes) per iteration -----------
	# %rsi -> x[8k], %rdx -> y[8k] on entry to each iteration.
.Lvloop:
	vmovupd	(%rsi), %ymm2		# x[8k+0 .. 8k+3]
	vmovupd	(%rdx), %ymm3		# y[8k+0 .. 8k+3]
	vmulpd	%ymm3, %ymm2, %ymm2	# products (low half of the block)
	vaddpd	%ymm2, %ymm0, %ymm0	# accA += products

	vmovupd	32(%rsi), %ymm4		# x[8k+4 .. 8k+7]
	vmovupd	32(%rdx), %ymm5		# y[8k+4 .. 8k+7]
	vmulpd	%ymm5, %ymm4, %ymm4	# products (high half of the block)
	vaddpd	%ymm4, %ymm1, %ymm1	# accB += products

	addq	$64, %rsi		# stride of one block = 8 doubles
	addq	$64, %rdx
	decq	%rcx			# DEC sets ZF -> JNZ works
	jnz	.Lvloop

	# --- reduce the 8 lanes to one scalar --------------------------
	# ymm0 = [a0 a1 a2 a3], ymm1 = [b0 b1 b2 b3]
	#   a0+a2, a1+a3  and  b0+b2, b1+b3  ->  s0, s1  ->  s0+s1
.Lreduce:
	vextractf128	$1, %ymm0, %xmm2	# high 128 bits of accA
	vaddpd	%xmm2, %xmm0, %xmm0		# (a0+a2, a1+a3)
	vextractf128	$1, %ymm1, %xmm2	# high 128 bits of accB
	vaddpd	%xmm2, %xmm1, %xmm1		# (b0+b2, b1+b3)
	vaddpd	%xmm1, %xmm0, %xmm0		# (s0, s1)
	vpermilpd	$1, %xmm0, %xmm2	# xmm2[0] = s1
	vaddsd	%xmm2, %xmm0, %xmm0		# xmm0[0] = s0 + s1

	# --- tail: the remaining (n & 7) elements ----------------------
	testq	%r8, %r8
	je	.Ldone			# nothing left (n multiple of 8)

.Ltail:
	vmovsd	(%rsi), %xmm2		# x[base+i]
	vmulsd	(%rdx), %xmm2, %xmm2	# * y[base+i]
	vaddsd	%xmm2, %xmm0, %xmm0	# accumulate
	addq	$8, %rsi		# advance one double (8 bytes)
	addq	$8, %rdx
	decq	%r8
	jnz	.Ltail

.Ldone:
	vzeroupper			# avoid AVX/SSE transition penalties in caller
	ret
	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
