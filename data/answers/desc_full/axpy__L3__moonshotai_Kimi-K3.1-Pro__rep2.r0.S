	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	# RDI = n, XMM0 = a, RSI = x, RDX = y
	vbroadcastsd	%xmm0, %ymm1

	cmpq	$16, %rdi
	jb	.Lcheck_four

	.p2align 4
.Lloop_sixteen:
	vmovupd	0(%rsi), %ymm2
	vmovupd	32(%rsi), %ymm3
	vmovupd	64(%rsi), %ymm4
	vmovupd	96(%rsi), %ymm5

	vmulpd	%ymm1, %ymm2, %ymm2
	vmulpd	%ymm1, %ymm3, %ymm3
	vmulpd	%ymm1, %ymm4, %ymm4
	vmulpd	%ymm1, %ymm5, %ymm5

	vaddpd	0(%rdx), %ymm2, %ymm2
	vaddpd	32(%rdx), %ymm3, %ymm3
	vaddpd	64(%rdx), %ymm4, %ymm4
	vaddpd	96(%rdx), %ymm5, %ymm5

	vmovupd	%ymm2, 0(%rdx)
	vmovupd	%ymm3, 32(%rdx)
	vmovupd	%ymm4, 64(%rdx)
	vmovupd	%ymm5, 96(%rdx)

	addq	$128, %rsi
	addq	$128, %rdx
	subq	$16, %rdi
	cmpq	$16, %rdi
	jae	.Lloop_sixteen

.Lcheck_four:
	cmpq	$4, %rdi
	jb	.Ltail

	.p2align 4
.Lloop_four:
	vmovupd	(%rsi), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%rdx), %ymm2, %ymm2
	vmovupd	%ymm2, (%rdx)

	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rdi
	cmpq	$4, %rdi
	jae	.Lloop_four

.Ltail:
	testq	%rdi, %rdi
	jz	.Ldone

	.p2align 4
.Lloop_scalar:
	vmovsd	(%rsi), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	(%rdx), %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx)

	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jnz	.Lloop_scalar

.Ldone:
	vzeroupper
	ret
	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
