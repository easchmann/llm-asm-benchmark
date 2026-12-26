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
	vmovdqu	(%r14, %r10, 8), %xmm2
	vmovdqu	16(%r14, %r10, 8), %xmm3
	vmovdqu	32(%r14, %r10, 8), %xmm4
	vmovdqu	48(%r14, %r10, 8), %xmm5

	# Gather x[col[k]]...x[col[k+7]]
	vgatherdqp	%rbx, %xmm2, %xmm6, 1
	vgatherdqp	%rbx, %xmm3, %xmm7, 1
	vgatherdqp	%rbx, %xmm4, %xmm8, 1
	vgatherdqp	%rbx, %xmm5, %xmm9, 1

	# Load 8 val values
	vmovupd	(%r15, %r10, 8), %xmm10
	vmovupd	16(%r15, %r10, 8), %xmm11
	vmovupd	32(%r15, %r10, 8), %xmm12
	vmovupd	48(%r15, %r10, 8), %xmm13

	# Multiply and accumulate: ymm1 += ymm_x * ymm_val
	vmulpd	%xmm6, %xmm10, %xmm10
	vmulpd	%xmm7, %xmm11, %xmm11
	vmulpd	%xmm8, %xmm12, %xmm12
	vmulpd	%xmm9, %xmm13, %xmm13

	vaddpd	%xmm10, %xmm1, %xmm1
	vaddpd	%xmm11, %xmm2, %xmm2
	vaddpd	%xmm12, %xmm3, %xmm3
	vaddpd	%xmm13, %xmm4, %xmm4
	# Combine lower and upper 128 bits
	vaddpd	%xmm2, %xmm1, %xmm1
	vaddpd	%xmm3, %xmm4, %xmm4
	vaddpd	%xmm4, %xmm1, %xmm1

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
	# Reduce ymm1 (8 doubles) to a single double
	# ymm1: [d0, d1, d2, d3, d4, d5, d6, d7]
	vextractf128	$1, %ymm1, %xmm2	# xmm2 = [d4, d5, d6, d7]
	vaddpd	%xmm2, %xmm1, %xmm1	# xmm1 = [d0+d4, d1+d5, d2+d6, d3+d7]

	# Reduce 4 doubles in xmm1
	vpermilpd	$0b0100, %xmm1, %xmm2	# xmm2 = [d1+d5, d0+d4, d3+d7, d2+d6]
	vaddpd	%xmm1, %xmm2, %xmm2	# xmm2 = [d0+d1+d4+d5, d0+d1+d4+d5, d2+d3+d6+d7, d2+d3+d6+d7]
	vextractf128	$1, %ymm2, %xmm3	# xmm3 = [d2+d3+d6+d7, d2+d3+d6+d7, ...]
	vaddsd	%xmm3, %xmm2, %xmm2	# xmm2 = total sum of ymm1

	# Add scalar remainder
	vaddsd	%xmm0, %xmm2, %xmm2

	# Store to y[i]
	movsd	%xmm2, (%rbp, %rcx, 8)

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
