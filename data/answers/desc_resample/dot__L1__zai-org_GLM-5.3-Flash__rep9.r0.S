# double dot(long n, const double *x, const double *y)
# System V AMD64: n -> rdi, x -> rsi, y -> rdx, return in xmm0
# Uses AVX (256-bit) for the bulk, scalar SSE2 for the tail.

	.text
	.globl dot
	.type  dot, @function
dot:
	# zero the vector accumulator (ymm0) and scalar tail accumulator (xmm3)
	vpxor	%xmm0, %xmm0, %xmm0
	vpxor	%xmm3, %xmm3, %xmm3

	# --- main loop: 4 doubles per iteration, unaligned 256-bit loads ---
.Lmain:
	cmpq	$4, %rdi
	jb	.Ltail

	vmovupd	(%rsi), %ymm1
	vmovupd	(%rdx), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rdi
	jmp	.Lmain

	# --- tail loop: remaining 1..3 elements one at a time ---
.Ltail:
	testq	%rdi, %rdi
	jz	.Lreduce

	movsd	(%rsi), %xmm1
	mulsd	(%rdx), %xmm1
	addsd	%xmm1, %xmm3

	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jmp	.Ltail

	# --- horizontal reduction of ymm0 ---
.Lreduce:
	vextractf128	$1, %ymm0, %xmm1	# xmm1 = [d2, d3]
	vaddpd		%xmm1, %xmm0, %xmm0	# xmm0 = [d0+d2, d1+d3]
	vhaddpd		%xmm0, %xmm0, %xmm0	# low lane = d0+d1+d2+d3
	vaddsd		%xmm3, %xmm0, %xmm0	# add scalar tail sum
	ret

	.size dot, .-dot
	.section .note.GNU-stack,"",@progbits
