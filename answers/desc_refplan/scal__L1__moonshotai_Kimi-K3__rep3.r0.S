	.text
	.globl	scal
	.type	scal, @function
scal:
	# rdi = n, rsi = x, xmm0 = a
	vbroadcastsd	%xmm0, %ymm0	# ymm0 = [a, a, a, a]; xmm0 still holds a
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n & -4: end of the vector part
	xorl	%ecx, %ecx		# i = 0

	# Vector part: process 4 doubles per iteration
.Lvec_loop:
	cmpq	%rax, %rcx
	jge	.Lscalar_loop
	vmovupd	(%rsi,%rcx,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi,%rcx,8)
	addq	$4, %rcx
	jmp	.Lvec_loop

	# Scalar part: remaining 0-3 elements
.Lscalar_loop:
	cmpq	%rdi, %rcx
	jge	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi,%rcx,8)
	incq	%rcx
	jmp	.Lscalar_loop

.Ldone:
	vzeroupper
	ret
	.size	scal, .-scal
	.section	.note.GNU-stack,"",@progbits
