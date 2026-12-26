	.globl scal

scal:
	movq	%rdi, %rax
	andq	$3, %rax
	movq	%rdi, %rcx
	shrq	$2, %rcx

	# a is in %xmm0, x pointer is in %rsi
	# Broadcast a to ymm1 for vector ops
	vbroadcastsd %xmm0, %ymm1
	# Preserve a in %xmm2 for the tail loop
	movsd	%xmm0, %xmm2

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
	vmulsd	(%rsi), %xmm2, %xmm0
	vmovsd	%xmm0, (%rsi)
	addq	$8, %rsi
	decq	%rax
	jnz	.Ltail_loop

.Ldone:
	vzeroupper
	ret
