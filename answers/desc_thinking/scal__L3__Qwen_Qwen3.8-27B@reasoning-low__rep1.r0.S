	.globl scal
scal:
	# %rdi = n, %xmm0 = a, %rsi = x

	movq	%rdi, %rcx
	movq	%rdi, %rax
	andq	$3, %rax
	shrq	$2, %rcx

	vbroadcastsd %xmm0, %ymm1

	.align 6
.Lloop4:
	vmovupd	0(%rsi), %ymm0
	vmulpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, 0(%rsi)
	addq	$32, %rsi
	decq	%rcx
	jne	.Lloop4

.Lrem:
	testq	%rax, %rax
	jz	.Ldone
	vmovsd	0(%rsi), %xmm0
	vmulsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, 0(%rsi)
	addq	$8, %rsi
	decq	%rax
	jmp	.Lrem
.Ldone:
	vzeroupper
	ret
