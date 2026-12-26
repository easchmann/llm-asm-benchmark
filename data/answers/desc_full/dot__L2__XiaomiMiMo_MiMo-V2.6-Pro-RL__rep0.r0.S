	.file	"dot.S"
	.text
	.globl	dot
	.type	dot, @function
dot:
	# System V AMD64:  rdi = n, rsi = x, rdx = y;  result returned in xmm0
	#
	# Strategy: 4 AVX accumulators of 4 doubles each, processing 16
	# elements per main-loop iteration; then a 4-wide AVX cleanup loop;
	# then a scalar SSE2 loop for the last 0..3 elements.  All loads are
	# unaligned (vmovupd / movsd), so no alignment preconditions exist,
	# and the vector loops never read past the end of the arrays.

	vpxor	%ymm0, %ymm0, %ymm0	# accumulator 0 (4 partial sums)
	vpxor	%ymm1, %ymm1, %ymm1	# accumulator 1
	vpxor	%ymm2, %ymm2, %ymm2	# accumulator 2
	vpxor	%ymm3, %ymm3, %ymm3	# accumulator 3
	xorpd	%xmm6, %xmm6		# scalar tail accumulator

	movq	%rdi, %rcx		# rcx = remaining count
	cmpq	$16, %rcx
	jb	.Lrest

	.p2align 4
	# ---- main loop: 16 doubles (128 bytes) per iteration ----
.Lloop16:
	vmovupd	 0(%rsi), %ymm4
	vmovupd	 0(%rdx), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	vmovupd	32(%rsi), %ymm4
	vmovupd	32(%rdx), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1

	vmovupd	64(%rsi), %ymm4
	vmovupd	64(%rdx), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2

	vmovupd	96(%rsi), %ymm4
	vmovupd	96(%rdx), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3

	addq	$128, %rsi
	addq	$128, %rdx
	subq	$16,  %rcx
	cmpq	$16,  %rcx
	jae	.Lloop16

	# ---- 4-wide cleanup loop ----
.Lrest:
	cmpq	$4, %rcx
	jb	.Lscalar

	.p2align 4
.Lloop4:
	vmovupd	(%rsi), %ymm4
	vmovupd	(%rdx), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4,  %rcx
	cmpq	$4,  %rcx
	jae	.Lloop4

	# ---- scalar tail: 0..3 remaining elements ----
.Lscalar:
	testq	%rcx, %rcx
	jz	.Lreduce

.Lloop1:
	movsd	(%rsi), %xmm4
	movsd	(%rdx), %xmm5
	mulsd	%xmm5, %xmm4
	addsd	%xmm4, %xmm6

	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	jnz	.Lloop1

	# ---- horizontal reduction of the vector accumulators ----
.Lreduce:
	vaddpd	%ymm1, %ymm0, %ymm0	# acc0 += acc1
	vaddpd	%ymm3, %ymm2, %ymm2	# acc2 += acc3
	vaddpd	%ymm2, %ymm0, %ymm0	# acc0 += acc2  (4 partial sums)

	vextractf128 $1, %ymm0, %xmm1	# xmm1 = high 2 sums
	vaddpd	%xmm1, %xmm0, %xmm0	# xmm0 = [a0+a2, a1+a3, ...]
	vunpckhpd %xmm0, %xmm0, %xmm1	# xmm1[0] = a1+a3
	vaddsd	%xmm6, %xmm0, %xmm0	# add scalar tail sums
	vaddsd	%xmm1, %xmm0, %xmm0	# xmm0[0] = full dot product

	vzeroupper
	ret

	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
