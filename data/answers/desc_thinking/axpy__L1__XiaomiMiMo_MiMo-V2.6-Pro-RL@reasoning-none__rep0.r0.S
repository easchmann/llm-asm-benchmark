	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	# Arguments (System V AMD64): n=%rdi, a=%xmm0, x=%rsi, y=%rdx
	# y[i] = a * x[i] + y[i],  i = 0 .. n-1

	vbroadcastsd	%xmm0, %ymm5          # ymm5 <- a replicated 4x

	movq	%rdi, %rcx
	andq	$-4, %rcx               # rcx = bulk count (n rounded down to multiple of 4)

	xorl	%eax, %eax              # i = 0

.Lbulk:
	cmpq	%rcx, %rax
	jge	.Ltail

	vmovapd	(%rsi, %rax, 8), %ymm1
	vfmadd213pd	(%rdx, %rax, 8), %ymm5, %ymm1
	vmovapd	%ymm1, (%rdx, %rax, 8)

	addq	$4, %rax
	jmp	.Lbulk

.Ltail:
	cmpq	%rdi, %rax
	jge	.Ldone

	vmovsd	(%rsi, %rax, 8), %xmm1
	vfmadd213sd	(%rdx, %rax, 8), %xmm0, %xmm1   # xmm1 = a * x[i] + y[i]
	vmovsd	%xmm1, (%rdx, %rax, 8)

	addq	$1, %rax
	jmp	.Ltail

.Ldone:
	vzeroupper
	ret
	.size	axpy, .-axpy
