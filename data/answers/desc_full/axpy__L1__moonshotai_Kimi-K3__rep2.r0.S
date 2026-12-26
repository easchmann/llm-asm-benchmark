	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	testq	%rdi, %rdi
	jle	.Lret
	vbroadcastsd	%xmm0, %ymm0
	cmpq	$4, %rdi
	jb	.Ltail
.Lloop4:
	vmovupd	(%rsi), %ymm1
	vmovupd	(%rdx), %ymm2
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%rdx)
	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rdi
	cmpq	$4, %rdi
	jae	.Lloop4
.Ltail:
	testq	%rdi, %rdi
	jle	.Ldone
.Ltail_loop:
	vmovsd	(%rsi), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%rdx), %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jne	.Ltail_loop
.Ldone:
	vzeroupper
.Lret:
	ret
	.size	axpy, .-axpy
	.section	.note.GNU-stack,"",@progbits
