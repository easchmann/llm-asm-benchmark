/*
 * double nrm2(long n, const double *x)
 *   computes  sqrt( x[0]^2 + x[1]^2 + ... + x[n-1]^2 )
 *
 * GNU assembler, AT&T syntax, x86-64 Linux, System V AMD64 ABI
 *   rdi = n (long), rsi = x (const double *), result returned in xmm0
 * Uses SSE2 / AVX (256-bit) only.  Calls nothing, touches no callee-saved
 * registers and needs no stack.
 */

	.text
	.globl	nrm2
	.type	nrm2, @function
	.p2align 4
nrm2:
	testq	%rdi, %rdi			# n <= 0 -> return 0.0 (n >= 1 by contract)
	jle	.Lzero

	vxorpd	%ymm9, %ymm9, %ymm9		# scalar accumulator (tails / small n)

	cmpq	$8, %rdi			# very short arrays: plain sequential loop,
	jb	.Lscalar				# same rounding as the naive algorithm

	# four independent 4-wide accumulator vectors (breaks the dependency chain)
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	movq	%rdi, %rcx			# number of elements left

	.p2align 4
.Lv16:						# main loop: 16 doubles per pass
	cmpq	$16, %rcx
	jb	.Lv4
	vmovupd	(%rsi),   %ymm4			# unaligned loads: no alignment needed
	vmovupd	32(%rsi), %ymm5
	vmovupd	64(%rsi), %ymm6
	vmovupd	96(%rsi), %ymm7
	vmulpd	%ymm4, %ymm4, %ymm4
	vmulpd	%ymm5, %ymm5, %ymm5
	vmulpd	%ymm6, %ymm6, %ymm6
	vmulpd	%ymm7, %ymm7, %ymm7
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3
	addq	$128, %rsi
	subq	$16, %rcx
	jmp	.Lv16

	.p2align 4
.Lv4:						# 4 doubles per pass
	cmpq	$4, %rcx
	jb	.Ltail
	vmovupd	(%rsi), %ymm4
	vmulpd	%ymm4, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$32, %rsi
	subq	$4, %rcx
	jmp	.Lv4

.Ltail:						# 0..3 remaining elements, scalar
	testq	%rcx, %rcx
	jz	.Lreduce
	.p2align 4
.Ltail_loop:
	vmovsd	(%rsi), %xmm4
	vmulsd	%xmm4, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm9, %xmm9
	addq	$8, %rsi
	decq	%rcx
	jnz	.Ltail_loop

.Lreduce:					# horizontal sum of the vectors
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm4
	vaddpd	%xmm4, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	vaddsd	%xmm9, %xmm0, %xmm0		# fold in scalar tail
	vsqrtsd	%xmm0, %xmm0, %xmm0		# sqrt, no libm call
	vzeroupper
	ret

	.p2align 4
.Lscalar:					# n in 1..7: sequential accumulation
	vmovsd	(%rsi), %xmm4
	vmulsd	%xmm4, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm9, %xmm9
	addq	$8, %rsi
	decq	%rdi
	jnz	.Lscalar
	vsqrtsd	%xmm9, %xmm9, %xmm0
	vzeroupper
	ret

.Lzero:
	vxorpd	%xmm0, %xmm0, %xmm0
	ret

	.size	nrm2, .-nrm2
	.section	.note.GNU-stack,"",@progbits
