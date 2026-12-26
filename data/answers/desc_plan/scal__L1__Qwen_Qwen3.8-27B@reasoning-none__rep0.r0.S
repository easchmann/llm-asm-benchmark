	.text
	.globl scal
	.type scal, @function
scal:
	# void scal(long n, double a, double *x)
	# n in %edi, a in %xmm0, x in %rsi
	# Use AVX to process 4 doubles at a time in main loop.

	movq	%edi, %rax          # rax = n (remaining elements)
	vbroadcastsd	%xmm0, %ymm0  # ymm0 = broadcast of a
	vzeroupper                 # clear upper halves of YMM registers

	# Main loop: process 4 doubles at a time while rax >= 4
.Lmain_loop:
	cmpq	$4, %rax
	jl	.Lremainder_start
	vmovupd	(%rsi), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi)
	addq	$32, %rsi
	subq	$4, %rax
	jmp	.Lmain_loop

.Lremainder_start:
	# Remainder loop: process one double at a time while rax > 0
	cmpq	$0, %rax
	jle	.Ldone

.Lremainder_loop:
	vmovsd	(%rsi), %xmm1
	vmulpd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi)
	addq	$8, %rsi
	decq	%rax
	jg	.Lremainder_loop

.Ldone:
	vzeroupper
	ret

	.size scal, .-scal
	.section .note.GNU-stack, "", @progbits
