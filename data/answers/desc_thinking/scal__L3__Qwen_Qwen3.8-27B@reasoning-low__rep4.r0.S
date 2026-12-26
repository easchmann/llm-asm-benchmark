	.globl scal
scal:
	# rdi = n, xmm0 = a, rsi = x
	# Broadcast a to all 4 lanes of a YMM register
	vbroadcastsd	%xmm0, %ymm1

	# Main loop: process 4 doubles (32 bytes) at a time
.loop:
	vmovupd		(%rsi), %ymm2
	vymmulpd		%ymm1, %ymm2, %ymm2
	vmovupd		%ymm2, (%rsi)
	addq		$32, %rsi
	subq		$4, %rdi
	jae		.loop

	# Remainder: handle 0–3 remaining elements scalarly
.remainder:
	jz		.done
	movsd		(%rsi), %xmm2
	mulsd		%xmm1, %xmm2
	movsd		%xmm2, (%rsi)
	addq		$8, %rsi
	decq		%rdi
	jnz		.remainder
.done:
	ret
