	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	# rdi = n, xmm0 = a, rsi = x, rdx = y
	# rcx = i, rax = n & -4 (end of vector part)
	movq	%rdi, %rax
	andq	$-4, %rax
	xorl	%ecx, %ecx

	# broadcast a into all four lanes of ymm0;
	# the low lane (xmm0) still holds a for the scalar part
	vbroadcastsd	%xmm0, %ymm0

	# vector part: four doubles per iteration
	testq	%rax, %rax
	je	.Lscalar_check
.Lvector_loop:
	vmovupd	(%rsi,%rcx,8), %ymm1
	vmulpd	%ymm1, %ymm0, %ymm1
	vaddpd	(%rdx,%rcx,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%rdx,%rcx,8)
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jb	.Lvector_loop

.Lscalar_check:
	# scalar part: remaining n % 4 elements
	cmpq	%rdi, %rcx
	jae	.Ldone
.Lscalar_loop:
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	%xmm1, %xmm0, %xmm1
	vaddsd	(%rdx,%rcx,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx,%rcx,8)
	incq	%rcx
	cmpq	%rdi, %rcx
	jb	.Lscalar_loop

.Ldone:
	vzeroupper
	ret
	.size	axpy, .-axpy
	.section	.note.GNU-stack,"",@progbits
