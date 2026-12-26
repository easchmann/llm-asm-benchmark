	.text
	.globl	scal
	.type	scal, @function
scal:
	testq	%rdi, %rdi
	jle	.Lreturn

	cmpq	$4, %rdi
	jb	.Ltail

	/* Broadcast a to four double-precision lanes. */
	vbroadcastsd	%xmm0, %ymm1

	/* Compute the end pointer for the four-element loop. */
	movq	%rdi, %rax
	andq	$-4, %rax
	leaq	(%rsi,%rax,8), %rdx

.Lvector_loop:
	vmulpd	(%rsi), %ymm1, %ymm2
	vmovupd	%ymm2, (%rsi)
	addq	$32, %rsi
	cmpq	%rdx, %rsi
	jb	.Lvector_loop

	andq	$3, %rdi
	je	.Ldone

.Ltail:
	vmulsd	(%rsi), %xmm0, %xmm2
	vmovsd	%xmm2, (%rsi)
	addq	$8, %rsi
	decq	%rdi
	jne	.Ltail

.Ldone:
	vzeroupper
.Lreturn:
	ret

	.size	scal, .-scal
	.section	.note.GNU-stack,"",@progbits
