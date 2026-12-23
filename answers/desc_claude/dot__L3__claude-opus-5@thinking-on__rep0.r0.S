	.text
	.globl	dot
	.type	dot, @function
dot:
	# rdi = n, rsi = x, rdx = y, returns xmm0
	vxorpd	%xmm0, %xmm0, %xmm0
	vxorpd	%xmm1, %xmm1, %xmm1
	vxorpd	%xmm2, %xmm2, %xmm2
	vxorpd	%xmm3, %xmm3, %xmm3
	xorl	%eax, %eax			# i = 0

	movq	%rdi, %rcx
	subq	$16, %rcx			# rcx = n - 16
	js	.Lcombine			# n < 16 -> skip wide loop

	.p2align 4
.Lloop16:
	vmovupd	(%rsi,%rax,8), %ymm4
	vmovupd	32(%rsi,%rax,8), %ymm5
	vmovupd	64(%rsi,%rax,8), %ymm6
	vmovupd	96(%rsi,%rax,8), %ymm7
	vmulpd	(%rdx,%rax,8), %ymm4, %ymm4
	vmulpd	32(%rdx,%rax,8), %ymm5, %ymm5
	vmulpd	64(%rdx,%rax,8), %ymm6, %ymm6
	vmulpd	96(%rdx,%rax,8), %ymm7, %ymm7
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3
	addq	$16, %rax
	cmpq	%rcx, %rax
	jle	.Lloop16

.Lcombine:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	movq	%rdi, %rcx
	subq	$4, %rcx			# rcx = n - 4
	js	.Lhsum				# fewer than 4 left from start
	cmpq	%rcx, %rax
	jg	.Lhsum

	.p2align 4
.Lloop4:
	vmovupd	(%rsi,%rax,8), %ymm4
	vmulpd	(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$4, %rax
	cmpq	%rcx, %rax
	jle	.Lloop4

.Lhsum:
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	cmpq	%rdi, %rax
	jge	.Ldone

	.p2align 4
.Lloop1:
	vmovsd	(%rsi,%rax,8), %xmm4
	vmulsd	(%rdx,%rax,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	addq	$1, %rax
	cmpq	%rdi, %rax
	jl	.Lloop1

.Ldone:
	vzeroupper
	ret
	.size	dot, .-dot
	.section	.note.GNU-stack,"",@progbits
