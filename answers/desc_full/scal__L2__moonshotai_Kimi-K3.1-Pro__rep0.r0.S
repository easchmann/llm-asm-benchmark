	.text
	.globl	scal
	.type	scal, @function
scal:
	testq	%rdi, %rdi
	jle	.Lreturn

	vbroadcastsd	%xmm0, %ymm1

	cmpq	$16, %rdi
	jb	.Lcheck_four

	.p2align	4
.Lloop_sixteen:
	vmovupd	0(%rsi), %ymm2
	vmovupd	32(%rsi), %ymm3
	vmovupd	64(%rsi), %ymm4
	vmovupd	96(%rsi), %ymm5

	vmulpd	%ymm1, %ymm2, %ymm2
	vmulpd	%ymm1, %ymm3, %ymm3
	vmulpd	%ymm1, %ymm4, %ymm4
	vmulpd	%ymm1, %ymm5, %ymm5

	vmovupd	%ymm2, 0(%rsi)
	vmovupd	%ymm3, 32(%rsi)
	vmovupd	%ymm4, 64(%rsi)
	vmovupd	%ymm5, 96(%rsi)

	addq	$128, %rsi
	subq	$16, %rdi
	cmpq	$16, %rdi
	jae	.Lloop_sixteen

.Lcheck_four:
	cmpq	$4, %rdi
	jb	.Ltail

	.p2align	4
.Lloop_four:
	vmovupd	(%rsi), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rsi)

	addq	$32, %rsi
	subq	$4, %rdi
	cmpq	$4, %rdi
	jae	.Lloop_four

.Ltail:
	testq	%rdi, %rdi
	jz	.Ldone

	.p2align	4
.Lloop_scalar:
	vmulsd	(%rsi), %xmm0, %xmm2
	vmovsd	%xmm2, (%rsi)
	addq	$8, %rsi
	decq	%rdi
	jne	.Lloop_scalar

.Ldone:
	vzeroupper
.Lreturn:
	ret
	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
