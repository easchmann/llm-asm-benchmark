	.text
	.globl	spmv
	.type	spmv, @function
spmv:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# args
	movq	%rdi, %r12		# r12 = nrows
	movq	%rdx, %r13		# r13 = rowptr
	movq	%rcx, %r14		# r14 = col
	movq	%r8,  %r15		# r15 = val
	movq	%r9,  %rbx		# rbx = x

	movq	16(%rbp), %r11		# r11 = y (7th arg)

	xorq	%r10, %r10		# r10 = row index i

.Lrow_loop:
	cmpq	%r12, %r10
	jge	.Ldone

	movq	(%r13, %r10, 8), %rsi	# s = rowptr[i]
	movq	8(%r13, %r10, 8), %rdx	# e = rowptr[i+1]

	vxorpd	%xmm1, %xmm1, %xmm1

	cmpq	%rdx, %rsi
	jge	.Lrow_store

.Lnz_loop:
	movq	(%r14, %rsi, 8), %rcx		# col index
	movsd	(%r15, %rsi, 8), %xmm2		# val
	movsd	(%rbx, %rcx, 8), %xmm3		# x[col]
	vmulsd	%xmm2, %xmm3, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	addq	$1, %rsi
	cmpq	%rdx, %rsi
	jl	.Lnz_loop

.Lrow_store:
	movsd	%xmm1, (%r11, %r10, 8)
	addq	$1, %r10
	jmp	.Lrow_loop

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
