	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	# Arguments: n = %rdi, a = %xmm0, x = %rsi, y = %rdx.
	vbroadcastsd	%xmm0, %ymm1

	xorl	%ecx, %ecx		# Element index.
	movq	%rdi, %rax
	andq	$-4, %rax		# Number of elements in full vectors.
	je	.Ltail

	.p2align 4
.Lvector_loop:
	vmovupd	(%rsi,%rcx,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm2	# a * x[i..i+3]
	vaddpd	(%rdx,%rcx,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%rdx,%rcx,8)

	addq	$4, %rcx
	cmpq	%rax, %rcx
	jb	.Lvector_loop

.Ltail:
	cmpq	%rdi, %rcx
	je	.Ldone

	vmovsd	(%rsi,%rcx,8), %xmm2
	vmulsd	%xmm2, %xmm0, %xmm2
	vaddsd	(%rdx,%rcx,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx,%rcx,8)

	incq	%rcx
	jmp	.Ltail

.Ldone:
	vzeroupper
	ret
	.size	axpy, .-axpy

	.section .note.GNU-stack,"",@progbits
