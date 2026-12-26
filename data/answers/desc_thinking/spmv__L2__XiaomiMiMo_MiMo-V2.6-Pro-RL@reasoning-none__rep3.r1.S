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
	subq	$8, %rsp		# keep 16-byte alignment

	movq	%rdx, %r11		# rowptr
	movq	%rcx, %r10		# col
	movq	%r8,  %r14		# val
	movq	%r9,  %r15		# x
	movq	16(%rbp), %r12		# y (7th parameter)
	# rdi = nrows, rsi = ncols

	xorl	%ecx, %ecx		# i = 0

.Lrows:
	cmpq	%rdi, %rcx
	jge	.Ldone

	movq	(%r11,%rcx,8), %rbx	# start = rowptr[i]
	movq	8(%r11,%rcx,8), %r13	# end   = rowptr[i+1]

	vpxor	%xmm0, %xmm0, %xmm0	# acc = 0

	cmpq	%rbx, %r13
	jle	.Lstore			# empty row

.Lbody:
	movq	(%r10,%rbx,8), %rax	# col[m]
	vmovsd	(%r15,%rax,8), %xmm1	# x[col[m]]
	vmulsd	(%r14,%rbx,8), %xmm1, %xmm1
	vaddsd	%xmm0, %xmm1, %xmm0

	addq	$1, %rbx
	cmpq	%rbx, %r13
	jg	.Lbody

.Lstore:
	vmovsd	%xmm0, (%r12,%rcx,8)

	addq	$1, %rcx
	jmp	.Lrows

.Ldone:
	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.section	.note.GNU-stack,"",@progbits
