	.globl scal
	.type scal, @function

scal:
	# System V ABI: rdi = n, xmm0 = a, rsi = x
	# Broadcast scalar a into all 4 lanes of a YMM register
	vbroadcastsd %xmm0, %ymm0

	# Split n into a multiple-of-4 part and a remainder (0–3)
	movq	%rdi, %rcx
	andq	$-4, %rcx
	subq	%rcx, %rdi
	shrq	$2, %rcx

	# Main loop: process 4 doubles per iteration
	testq	%rcx, %rcx
	jz	.Lscal_done_main

.Lscal_main_loop:
	vmovupd	0(%rsi), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, 0(%rsi)
	addq	$32, %rsi
	decq	%rcx
	jnz	.Lscal_main_loop

.Lscal_done_main:
	# Scalar epilogue for the remaining 0–3 elements
	testq	%rdi, %rdi
	jz	.Lscal_end

.Lscal_rem_loop:
	vmovsd	(%rsi), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi)
	addq	$8, %rsi
	decq	%rdi
	jnz	.Lscal_rem_loop

.Lscal_end:
	vzeroupper
	ret
