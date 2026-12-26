	.text
	.globl	dot
	.type	dot, @function
dot:
	# rdi = n, rsi = x, rdx = y  -> xmm0 = sum x[i]*y[i]
	vxorpd	%xmm0, %xmm0, %xmm0		# acc0 (also zeroes upper ymm0)
	vxorpd	%xmm1, %xmm1, %xmm1		# acc1
	vxorpd	%xmm2, %xmm2, %xmm2		# acc2
	vxorpd	%xmm3, %xmm3, %xmm3		# acc3

	movq	%rdi, %rcx			# remaining count
	xorl	%eax, %eax			# element index

	cmpq	$16, %rcx
	jl	.Ltail4

	.p2align 4
.Lloop16:
	vmovupd	(%rsi,%rax,8), %ymm4
	vmulpd	(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	vmovupd	32(%rsi,%rax,8), %ymm5
	vmulpd	32(%rdx,%rax,8), %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1

	vmovupd	64(%rsi,%rax,8), %ymm6
	vmulpd	64(%rdx,%rax,8), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2

	vmovupd	96(%rsi,%rax,8), %ymm7
	vmulpd	96(%rdx,%rax,8), %ymm7, %ymm7
	vaddpd	%ymm7, %ymm3, %ymm3

	addq	$16, %rax
	subq	$16, %rcx
	cmpq	$16, %rcx
	jge	.Lloop16

.Ltail4:
	cmpq	$4, %rcx
	jl	.Lreduce

	.p2align 4
.Lloop4:
	vmovupd	(%rsi,%rax,8), %ymm4
	vmulpd	(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$4, %rax
	subq	$4, %rcx
	cmpq	$4, %rcx
	jge	.Lloop4

.Lreduce:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0		# xmm0 = [a0+a2, a1+a3]
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0		# scalar total

	testq	%rcx, %rcx
	jle	.Ldone

	.p2align 4
.Lscalar:
	vmovsd	(%rsi,%rax,8), %xmm4
	vmulsd	(%rdx,%rax,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	addq	$1, %rax
	subq	$1, %rcx
	jnz	.Lscalar

.Ldone:
	vzeroupper
	ret
	.size	dot, .-dot
	.section	.note.GNU-stack,"",@progbits
