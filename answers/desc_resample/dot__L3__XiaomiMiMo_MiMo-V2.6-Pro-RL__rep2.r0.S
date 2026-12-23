	.file	"dot.S"

	.text
	.globl	dot
	.type	dot, @function
dot:
	# System V AMD64 ABI:  n in %rdi, x in %rsi, y in %rdx
	# Result returned in %xmm0.  No other function is called.

	movq	%rdi, %rcx		# %rcx = number of elements left
	vpxor	%ymm8, %ymm8, %ymm8	# accumulator for the scalar tail
	vpxor	%ymm0, %ymm0, %ymm0	# four accumulators to hide latency
	vpxor	%ymm1, %ymm1, %ymm1
	vpxor	%ymm2, %ymm2, %ymm2
	vpxor	%ymm3, %ymm3, %ymm3

	cmpq	$16, %rcx
	jb	.Ltry4

	.p2align 4
.Lbig:
	# 16 doubles (= 128 bytes) per iteration: 4 x 4-wide vector products
	vmovupd	(%rsi), %ymm4
	vmovupd	(%rdx), %ymm5
	vmovupd	32(%rsi), %ymm6
	vmovupd	32(%rdx), %ymm7
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	vmulpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm1, %ymm1

	vmovupd	64(%rsi), %ymm4
	vmovupd	64(%rdx), %ymm5
	vmovupd	96(%rsi), %ymm6
	vmovupd	96(%rdx), %ymm7
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	vmulpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm3, %ymm3

	addq	$128, %rsi
	addq	$128, %rdx
	subq	$16, %rcx
	cmpq	$16, %rcx
	jae	.Lbig

.Ltry4:
	# 4 doubles (32 bytes) per iteration
	cmpq	$4, %rcx
	jb	.Ltry1
	vmovupd	(%rsi), %ymm4
	vmovupd	(%rdx), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rcx
	jmp	.Ltry4

	.p2align 4
.Ltry1:
	# remaining 0..3 elements, handled one at a time (no out-of-bounds loads)
	testq	%rcx, %rcx
	jz	.Lreduce
.Lscalar:
	vmovsd	(%rsi), %xmm4
	vmovsd	(%rdx), %xmm5
	vmulsd	%xmm5, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm8, %xmm8	# %xmm8 lane 0 = tail sum
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	jnz	.Lscalar

.Lreduce:
	# horizontal reduction of the four vector accumulators
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0	# 4 partial sums in %ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	# [s0+s2, s1+s3]
	vpermilpd	$1, %xmm0, %xmm1	# swap the two 64-bit halves
	vaddsd	%xmm1, %xmm0, %xmm0	# full sum in %xmm0[63:0]
	vaddsd	%xmm8, %xmm0, %xmm0	# add the scalar-tail sum
	vzeroupper			# clean upper halves of all ymm regs
	ret

	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
