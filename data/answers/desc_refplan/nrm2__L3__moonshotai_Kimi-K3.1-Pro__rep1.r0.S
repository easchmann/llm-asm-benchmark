	.text
	.globl nrm2
	.type nrm2, @function
	.p2align 4
nrm2:
	# rdi = n, rsi = x, xmm0 = return value
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%rdi, %rax
	andq	$-4, %rax              # rax = n rounded down to a multiple of 4
	xorl	%ecx, %ecx             # i = 0

.Lvector_loop:
	cmpq	%rax, %rcx
	jge	.Lreduce
	vmovupd	(%rsi,%rcx,8), %ymm1
	vmulpd	%ymm1, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rcx
	jmp	.Lvector_loop

.Lreduce:
	# Sum the four vector accumulator lanes into xmm0[0].
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lscalar_loop:
	cmpq	%rdi, %rcx
	jge	.Lsquare_root
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rcx
	jmp	.Lscalar_loop

.Lsquare_root:
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vzeroupper
	ret
	.size nrm2, .-nrm2

	.section .note.GNU-stack,"",@progbits
