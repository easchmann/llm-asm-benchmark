	.globl dot
	.type dot, @function

dot:
	# %rdi = n, %rsi = x, %rdx = y

	movq	%rdi, %r11
	andq	$3, %r11		# r11 = n & 3 (remainder)
	shrq	$2, %rdi		# rdi = n >> 2 (main loop count)

	vxorpd	%ymm0, %ymm0, %ymm0

	# Main loop: process 4 doubles per iteration
.Lmain:
	vmovupd	(%rsi), %ymm1
	vmovupd	(%rdx), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rdi
	jnz	.Lmain

	# Horizontal sum of the 4 lanes in ymm0
	vextractf128 $1, %ymm0, %xmm1	# xmm1 = [lane2, lane3]
	vaddpd	%xmm1, %xmm0, %xmm0	# xmm0 = [lane0+lane2, lane1+lane3]
	movlhps	%xmm0, %xmm1		# xmm1 = [lane1+lane3, ...]
	addsd	%xmm1, %xmm0		# xmm0 = [total, ...]

	# Handle remainder (0..3 elements)
	testq	%r11, %r11
	je	.Ldone

.Lrem_loop:
	movsd	(%rsi), %xmm1
	mulsd	(%rdx), %xmm1
	addsd	%xmm1, %xmm0
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%r11
	jnz	.Lrem_loop

.Ldone:
	ret

.size dot, .-dot
