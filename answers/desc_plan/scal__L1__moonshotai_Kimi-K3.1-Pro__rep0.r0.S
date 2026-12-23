	.text
	.globl	scal
	.type	scal, @function
scal:
	/* Broadcast a into all four lanes of YMM1. */
	vbroadcastsd	%xmm0, %ymm1

.Lvector_test:
	cmpq	$4, %rdi
	jb	.Lremainder_test

	vmovupd	(%rsi), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rsi)

	addq	$32, %rsi
	subq	$4, %rdi
	jmp	.Lvector_test

.Lremainder_test:
	testq	%rdi, %rdi
	je	.Ldone

.Lscalar_loop:
	vmovsd	(%rsi), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, (%rsi)

	addq	$8, %rsi
	decq	%rdi
	jne	.Lscalar_loop

.Ldone:
	vzeroupper
	ret
	.size	scal, .-scal

	.section .note.GNU-stack,"",@progbits
