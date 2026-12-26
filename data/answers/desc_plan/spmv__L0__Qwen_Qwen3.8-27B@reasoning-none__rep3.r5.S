	.text
	.globl spmv
	.type spmv, @function

spmv:
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbp
	pushq	%rbx

	# Save arguments
	movq	%rdi, %r13		# r13 = nrows
	movq	%rdx, %r12		# r12 = rowptr
	movq	%rcx, %r14		# r14 = col
	movq	%r8,	%r15		# r15 = val
	movq	%r9,	%rbx		# rbx = x
	movq	8(%rsp), %rbp	# rbp = y

	xorl	%ecx, %ecx		# i = 0

.Louter_loop:
	cmpq	%r13, %rcx		# if i >= nrows
	jge	.Lend

	# Load start = rowptr[i], end = rowptr[i+1]
	movq	(%r12, %rcx, 8), %rax	# rax = rowptr[i]
	movq	8(%r12, %rcx, 8), %r11	# r11 = rowptr[i+1]

	subq	%rax, %r11		# r11 = count = end - start
	movq	%rax, %r10		# r10 = k = start

	# Zero scalar remainder accumulator (xmm0)
	vxorpd	%xmm0, %xmm0, %xmm0

	# Zero vector accumulator (ymm1)
	vpxor	%ymm1, %ymm1, %ymm1

.Linner_vec_loop:
	cmpq	$8, %r11
	jl	.Linner_scalar

	# Load 8 col indices into ymm2
	vmovdqu	%ymm2, (%r14, %r10, 8)

	# Gather x[col[k]]...x[col[k+7]]
	# vgatherdqp dst, src_idx, base, mask
	vgatherqpd	%ymm3, (%rbx), %ymm2, 1

	# Load 8 val values
	vmovupd	%ymm4, (%r15, %r10, 8)

	# Multiply: ymm5 = x_vals * val_vals
	vmulpd	%ymm4, %ymm3, %ymm5

	# Accumulate: ymm1 += ymm5
	vaddpd	%ymm5, %ymm1, %ymm1

	addq	$8, %r10
	subq	$8, %r11
	jmp	.Linner_vec_loop

.Linner_scalar:
	cmpq	$0, %r11
	je	.Laccumulate

	# Load col[k]
	movq	(%r14, %r10, 8), %rax

	# Load x[col[k]]
	movsd	(%rbx, %rax, 8), %xmm2

	# Load val[k]
	movsd	(%r15, %r10, 8), %xmm3

	# Multiply and add to scalar accumulator (xmm0)
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0

	addq	$1, %r10
	decq	%r11
	jmp	.Linner_scalar

.Laccumulate:
	# Reduce ymm1 (4 doubles) to a single double
	# ymm1: [d0, d1, d2, d3]
	vextractf128	$1, %ymm1, %xmm2	# xmm2 = [d2, d3]
	vaddpd	%xmm2, %xmm1, %xmm1	# xmm1 = [d0+d2, d1+d3]

	# Reduce 2 doubles in xmm1 to 1
	# xmm1 = [a, b] where a=d0+d2, b=d1+d3
	# Get high double b into xmm2
	vmovhpd	%xmm1, %xmm2		# xmm2 low = b
	vaddsd	%xmm2, %xmm1, %xmm1	# xmm1 low = a + b

	# Add scalar remainder
	vaddsd	%xmm0, %xmm1, %xmm1	# xmm1 = (sum of ymm1) + rem_sum

	# Store to y[i]
	movsd	%xmm1, (%rbp, %rcx, 8)

	incq	%rcx
	jmp	.Louter_loop

.Lend:
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret

	.size spmv, .-spmv
