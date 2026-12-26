	.text
	.globl	spmv
	.type	spmv, @function
spmv:
	# Load the output pointer and initialize the CSR position/pointers.
	movq	8(%rsp), %r10
	movq	(%rdx), %r11
	leaq	(%rcx,%r11,8), %rcx
	leaq	(%r8,%r11,8), %r8

	.p2align	4
.Lrow_loop:
	# RSI = rowptr[i+1] - rowptr[i], the number of nonzeros.
	movq	8(%rdx), %rax
	movq	%rax, %rsi
	subq	%r11, %rsi
	movq	%rax, %r11

	vxorpd	%ymm0, %ymm0, %ymm0
	cmpq	$4, %rsi
	jb	.Lreduce

	.p2align	4
.Lvector_loop:
	vmovdqu	(%rcx), %ymm2
	vmovupd	(%r8), %ymm1

	# The gather destroys its mask, so recreate it for every iteration.
	vpcmpeqd	%ymm4, %ymm4, %ymm4
	vgatherqpd	%ymm4, (%r9,%ymm2,8), %ymm3

	vmulpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	addq	$32, %rcx
	addq	$32, %r8
	subq	$4, %rsi
	cmpq	$4, %rsi
	jae	.Lvector_loop

.Lreduce:
	# Reduce the four vector lanes to one scalar double.
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	testq	%rsi, %rsi
	je	.Lstore

	.p2align	4
.Lscalar_loop:
	movq	(%rcx), %rax
	vmovsd	(%r8), %xmm1
	vmovsd	(%r9,%rax,8), %xmm2
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	addq	$8, %rcx
	addq	$8, %r8
	subq	$1, %rsi
	jne	.Lscalar_loop

.Lstore:
	vmovsd	%xmm0, (%r10)
	addq	$8, %rdx
	addq	$8, %r10
	decq	%rdi
	jne	.Lrow_loop

	vzeroupper
	ret
	.size	spmv, .-spmv

	.section	.note.GNU-stack,"",@progbits
