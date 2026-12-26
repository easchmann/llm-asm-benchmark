	.globl scal

scal:
	movq	%rdi, %rax
	andq	$3, %rax
	movq	%rdi, %rcx
	shrq	$2, %rcx

	movsd	%xmm0, %xmm3
	vmovddup %xmm0, %ymm1

	testq	%rcx, %rcx
	jz	.Ltail

.Lmain:
	vmulpd	(%rsi), %ymm1, %ymm0
	vmovupd %ymm0, (%rsi)
	addq	$32, %rsi
	decq	%rcx
	jnz	.Lmain

.Ltail:
	testq	%rax, %rax
	jz	.Ldone

.Ltail_loop:
	vmulsd	%xmm3, (%rsi), %xmm0
	vmovsd	%xmm0, (%rsi)
	addq	$8, %rsi
	decq	%rax
	jnz	.Ltail_loop

.Ldone:
	vzeroupper
	ret
