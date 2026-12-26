	.globl scal

scal:
	movq	%rdi, %rax
	andq	$3, %rax
	movq	%rdi, %rcx
	shrq	$2, %rcx

	# Broadcast a (xmm0) to all 4 lanes of ymm1
	vshufpd	$0, %xmm0, %xmm0, %xmm1
	vinserti128 $1, %xmm1, %xmm1, %ymm1

	testq	%rcx, %rcx
	jz	.Ltail

.Lmain:
	vmulpd	(%rsi), %ymm1, %ymm0
	vmovupd	%ymm0, (%rsi)
	addq	$32, %rsi
	decq	%rcx
	jnz	.Lmain

.Ltail:
	testq	%rax, %rax
	jz	.Ldone

.Ltail_loop:
	vmovsd	(%rsi), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm0
	vmovsd	%xmm0, (%rsi)
	addq	$8, %rsi
	decq	%rax
	jnz	.Ltail_loop

.Ldone:
	vzeroupper
	ret
