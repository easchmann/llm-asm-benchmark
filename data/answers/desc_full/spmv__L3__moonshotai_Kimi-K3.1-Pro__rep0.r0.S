	.text
	.globl	spmv
	.type	spmv, @function

spmv:
	# The seventh argument, y, is passed on the stack.
	movq	8(%rsp), %r10

	# Keep a pointer to the current rowptr entry in rdx, and use rdi
	# as the address just past the final row's starting entry.
	leaq	(%rdx,%rdi,8), %rdi

.Lrow_loop:
	movq	(%rdx), %rax		# rax = current nonzero index
	movq	8(%rdx), %rsi		# rsi = end of current row
	addq	$8, %rdx

	vxorpd	%xmm0, %xmm0, %xmm0	# sum / first accumulator

	cmpq	%rsi, %rax
	jge	.Lstore_row		# empty row

	# Rows with at least four entries use four independent accumulators.
	leaq	4(%rax), %r11
	cmpq	%rsi, %r11
	jg	.Lscalar_test

	vxorpd	%xmm1, %xmm1, %xmm1
	vxorpd	%xmm2, %xmm2, %xmm2
	vxorpd	%xmm3, %xmm3, %xmm3

	.p2align 4
.Lfour_loop:
	movq	(%rcx,%rax,8), %r11
	vmovsd	(%r8,%rax,8), %xmm4
	vmulsd	(%r9,%r11,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0

	movq	8(%rcx,%rax,8), %r11
	vmovsd	8(%r8,%rax,8), %xmm4
	vmulsd	(%r9,%r11,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm1, %xmm1

	movq	16(%rcx,%rax,8), %r11
	vmovsd	16(%r8,%rax,8), %xmm4
	vmulsd	(%r9,%r11,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	movq	24(%rcx,%rax,8), %r11
	vmovsd	24(%r8,%rax,8), %xmm4
	vmulsd	(%r9,%r11,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3

	addq	$4, %rax
	leaq	4(%rax), %r11
	cmpq	%rsi, %r11
	jle	.Lfour_loop

	# Reduce the four partial sums; any remaining entries are handled below.
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

.Lscalar_test:
	cmpq	%rsi, %rax
	jge	.Lstore_row

	.p2align 4
.Lscalar_loop:
	movq	(%rcx,%rax,8), %r11
	vmovsd	(%r8,%rax,8), %xmm4
	vmulsd	(%r9,%r11,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0

	incq	%rax
	cmpq	%rsi, %rax
	jl	.Lscalar_loop

.Lstore_row:
	vmovsd	%xmm0, (%r10)
	addq	$8, %r10
	cmpq	%rdi, %rdx
	jne	.Lrow_loop

	vzeroupper
	ret

	.size	spmv, .-spmv
	.section	.note.GNU-stack,"",@progbits
