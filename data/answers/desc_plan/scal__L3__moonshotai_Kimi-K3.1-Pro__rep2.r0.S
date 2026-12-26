	.text
	.globl	scal
	.type	scal, @function
scal:
	# RDI = n, RSI = x, XMM0 = a
	vbroadcastsd	%xmm0, %ymm1

	movq		%rdi, %rcx
	andq		$-4, %rcx          # RCX = n rounded down to a multiple of 4
	xorl		%eax, %eax         # RAX = element index

	testq		%rcx, %rcx
	je		.Ltail_test

.Lvector_loop:
	vmovupd		(%rsi,%rax,8), %ymm2
	vmulpd		%ymm1, %ymm2, %ymm2
	vmovupd		%ymm2, (%rsi,%rax,8)

	addq		$4, %rax
	cmpq		%rcx, %rax
	jb		.Lvector_loop

.Ltail_test:
	cmpq		%rdi, %rax
	jae		.Ldone

.Lscalar_loop:
	vmovsd		(%rsi,%rax,8), %xmm2
	vmulsd		%xmm0, %xmm2, %xmm2
	vmovsd		%xmm2, (%rsi,%rax,8)

	incq		%rax
	cmpq		%rdi, %rax
	jb		.Lscalar_loop

.Ldone:
	vzeroupper
	ret
	.size	scal, .-scal

	.section .note.GNU-stack,"",@progbits
