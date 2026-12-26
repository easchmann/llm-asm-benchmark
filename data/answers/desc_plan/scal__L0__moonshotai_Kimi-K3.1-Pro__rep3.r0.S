	.text
	.globl scal
	.type scal, @function

scal:
	# XMM1 = [a, a]
	movapd	%xmm0, %xmm1
	unpcklpd %xmm1, %xmm1

	# RAX = i, RCX = n rounded down to an even number
	xorl	%eax, %eax
	movq	%rdi, %rcx
	andq	$-2, %rcx

.Lvector_loop:
	cmpq	%rcx, %rax
	jae	.Ltail

	movupd	(%rsi,%rax,8), %xmm2
	mulpd	%xmm1, %xmm2
	movupd	%xmm2, (%rsi,%rax,8)

	addq	$2, %rax
	jmp	.Lvector_loop

.Ltail:
	cmpq	%rdi, %rax
	jae	.Ldone

	movsd	(%rsi,%rax,8), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	%xmm2, (%rsi,%rax,8)

.Ldone:
	ret

	.size scal, .-scal
	.section .note.GNU-stack,"",@progbits
