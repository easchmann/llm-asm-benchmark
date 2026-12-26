	.globl scal
scal:
	# rdi = n, xmm0 = a, rsi = x
	vbroadcastsd	%xmm0, %ymm1

	# Only enter vector loop if n >= 4
	cmpq	$4, %rdi
	jb		.remainder

.loop:
	vmovupd		(%rsi), %ymm2
	vmulpd		%ymm1, %ymm2, %ymm2
	vmovupd		%ymm2, (%rsi)
	addq		$32, %rsi
	subq		$4, %rdi
	cmpq		$4, %rdi
	jae		.loop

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
