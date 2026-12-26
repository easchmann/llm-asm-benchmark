	.text
	.globl	scal
	.type	scal, @function
scal:
	/* Broadcast a to all four lanes of ymm1. */
	vbroadcastsd	%xmm0, %ymm1

	/* Process four doubles per iteration. */
	movq	%rdi, %rcx
	shrq	$2, %rcx
	jz	.Ltail

	.p2align 4
.Lvector_loop:
	vmovupd	(%rsi), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rsi)
	addq	$32, %rsi
	decq	%rcx
	jnz	.Lvector_loop

.Ltail:
	/* Handle the remaining zero to three elements. */
	andq	$3, %rdi
	jz	.Ldone

.Lscalar_loop:
	vmulsd	(%rsi), %xmm0, %xmm2
	vmovsd	%xmm2, (%rsi)
	addq	$8, %rsi
	decq	%rdi
	jnz	.Lscalar_loop

.Ldone:
	vzeroupper
	ret
	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
