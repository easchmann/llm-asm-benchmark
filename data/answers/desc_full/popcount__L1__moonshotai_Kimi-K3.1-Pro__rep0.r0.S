	.text
	.globl	popcount
	.type	popcount, @function

popcount:
	# Constants for the SWAR population-count algorithm.
	movabsq	$0x5555555555555555, %r8
	movabsq	$0x3333333333333333, %r9
	movabsq	$0x0f0f0f0f0f0f0f0f, %r10
	movabsq	$0x0101010101010101, %r11

	# Broadcast the masks for processing four elements at a time.
	vmovq	%r8, %xmm4
	vpbroadcastq	%xmm4, %ymm4
	vmovq	%r9, %xmm5
	vpbroadcastq	%xmm5, %ymm5
	vmovq	%r10, %xmm6
	vpbroadcastq	%xmm6, %ymm6
	vpxor	%ymm7, %ymm7, %ymm7

	cmpq	$4, %rdi
	jl	.Ltail_test

	.p2align 4
.Lvector_loop:
	vmovdqu	(%rsi), %ymm0

	# x -= (x >> 1) & 0x5555555555555555
	vpsrlq	$1, %ymm0, %ymm1
	vpand	%ymm4, %ymm1, %ymm1
	vpsubq	%ymm1, %ymm0, %ymm0

	# x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
	vpand	%ymm5, %ymm0, %ymm2
	vpsrlq	$2, %ymm0, %ymm1
	vpand	%ymm5, %ymm1, %ymm1
	vpaddq	%ymm1, %ymm2, %ymm0

	# Each byte now receives the population count of that byte.
	vpsrlq	$4, %ymm0, %ymm1
	vpaddq	%ymm1, %ymm0, %ymm0
	vpand	%ymm6, %ymm0, %ymm0

	# Sum each group of eight byte counts into one 64-bit result.
	vpsadbw	%ymm7, %ymm0, %ymm0
	vmovdqu	%ymm0, (%rdx)

	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rdi
	cmpq	$4, %rdi
	jge	.Lvector_loop

.Ltail_test:
	testq	%rdi, %rdi
	je	.Ldone

	.p2align 4
.Lscalar_loop:
	movq	(%rsi), %rax

	movq	%rax, %rcx
	shrq	$1, %rcx
	andq	%r8, %rcx
	subq	%rcx, %rax

	movq	%rax, %rcx
	andq	%r9, %rax
	shrq	$2, %rcx
	andq	%r9, %rcx
	addq	%rcx, %rax

	movq	%rax, %rcx
	shrq	$4, %rcx
	addq	%rcx, %rax
	andq	%r10, %rax

	# The multiplication sums the eight byte counts in the top byte.
	imulq	%r11, %rax
	shrq	$56, %rax
	movq	%rax, (%rdx)

	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jne	.Lscalar_loop

.Ldone:
	vzeroupper
	ret

	.size	popcount, .-popcount
	.section	.note.GNU-stack,"",@progbits
