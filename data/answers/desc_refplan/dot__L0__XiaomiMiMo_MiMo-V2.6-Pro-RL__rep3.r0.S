	.text
	.globl	dot
	.type	dot, @function
dot:
	# rdi = n, rsi = x, rdx = y, result -> xmm0
	xorl	%ecx, %ecx		# i = 0
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n & -4 (count for vector part)
	vxorpd	%ymm0, %ymm0, %ymm0	# vector accumulator = 0.0
	testq	%rax, %rax
	jz	.Lreduce

	.p2align 4,,15
.Lvec:
	vmovupd	(%rsi,%rcx,8), %ymm1	# x[i..i+3]
	vmulpd	(%rdx,%rcx,8), %ymm1, %ymm1	# y[i..i+3] * x[i..i+3]
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jb	.Lvec

.Lreduce:
	vextractf128	$1, %ymm0, %xmm1	# upper 4 lanes -> xmm1
	vaddpd	%xmm1, %xmm0, %xmm0		# sum both 128-bit halves
	vunpckhpd	%xmm0, %xmm0, %xmm1	# xmm1[0] = xmm0[1]
	vaddsd	%xmm1, %xmm0, %xmm0		# scalar sum in xmm0[0]

	cmpq	%rdi, %rcx
	jae	.Ldone

	.p2align 4,,15
.Lsca:
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	(%rdx,%rcx,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$1, %rcx
	cmpq	%rdi, %rcx
	jb	.Lsca

.Ldone:
	vzeroupper
	ret

	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
