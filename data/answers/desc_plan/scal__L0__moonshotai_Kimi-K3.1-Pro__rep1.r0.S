	.text
	.globl scal
	.type scal, @function
scal:
	movq	%rdi, %rdx
	andq	$-4, %rdx
	xorl	%eax, %eax

	# YMM1 = {a, a, a, a}, leaving the scalar value in XMM0 unchanged.
	vunpcklpd	%xmm0, %xmm0, %xmm1
	vinsertf128	$1, %xmm1, %ymm1, %ymm1

.Lscal_vector:
	cmpq	%rdx, %rax
	jae	.Lscal_tail

	vmovupd	(%rsi,%rax,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rsi,%rax,8)

	addq	$4, %rax
	jmp	.Lscal_vector

.Lscal_tail:
	cmpq	%rdi, %rax
	jge	.Lscal_done

	vmovsd	(%rsi,%rax,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, (%rsi,%rax,8)

	incq	%rax
	jmp	.Lscal_tail

.Lscal_done:
	vzeroupper
	ret
	.size scal, .-scal

	.section .note.GNU-stack,"",@progbits
