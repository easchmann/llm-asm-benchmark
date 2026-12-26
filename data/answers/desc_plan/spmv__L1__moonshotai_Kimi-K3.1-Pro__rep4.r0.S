	.text
	.globl	spmv
	.type	spmv, @function
spmv:
	# Load y and position the col/val pointers at rowptr[0].
	movq	8(%rsp), %r10
	movq	(%rdx), %rax
	leaq	(%rcx,%rax,8), %r11
	leaq	(%r8,%rax,8), %r8

.Lrow_loop:
	# RSI = col + rowptr[i+1], the end of the current row.
	movq	8(%rdx), %rax
	leaq	(%rcx,%rax,8), %rsi

	# YMM0 holds four partial sums.
	vxorpd	%ymm0, %ymm0, %ymm0

.Lvector_test:
	movq	%rsi, %rax
	subq	%r11, %rax
	cmpq	$32, %rax
	jl	.Lreduce

	# Process four nonzeros.
	vmovdqu	(%r11), %ymm2
	vmovupd	(%r8), %ymm1
	vpcmpeqq	%ymm4, %ymm4, %ymm4
	vgatherqpd	%ymm4, (%r9,%ymm2,8), %ymm3
	vmulpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	addq	$32, %r11
	addq	$32, %r8
	jmp	.Lvector_test

.Lreduce:
	# Reduce the four vector lanes to the low double of XMM0.
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	# Handle the remaining zero to three nonzeros.
	cmpq	%rsi, %r11
	je	.Lstore_row

.Lscalar_loop:
	movq	(%r11), %rax
	vmovsd	(%r8), %xmm1
	vmulsd	(%r9,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	addq	$8, %r11
	addq	$8, %r8
	cmpq	%rsi, %r11
	jne	.Lscalar_loop

.Lstore_row:
	vmovsd	%xmm0, (%r10)
	addq	$8, %r10
	addq	$8, %rdx
	decq	%rdi
	jne	.Lrow_loop

	vzeroupper
	ret
	.size	spmv, .-spmv

	.section	.note.GNU-stack,"",@progbits
