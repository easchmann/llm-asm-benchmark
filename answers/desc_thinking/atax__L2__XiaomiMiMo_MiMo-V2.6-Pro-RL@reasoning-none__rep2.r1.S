	.text
	.globl	atax
	.type	atax, @function
atax:
	# Arguments (System V AMD64 ABI):
	#   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Preserve arguments in callee-saved registers
	movq	%rdi, %r12              # r12 = m
	movq	%rsi, %r13              # r13 = n
	movq	%rdx, %r15              # r15 = A
	movq	%rcx, %r14              # r14 = x
	movq	%r8,  %r9               # r9  = y  (reuse scratch)
	movq	%r9,  %rbx              # rbx = tmp

	# ---------------------------------------------------------------
	# Part 1: tmp[i] = sum_j A[i*n + j] * x[j]   for i = 0..m-1
	# ---------------------------------------------------------------
	xorq	%r8, %r8                # i = 0
.Lrow_loop:
	movq	%r8, %rax
	imulq	%r13, %rax              # rax = i*n
	lea	(%r15, %rax, 8), %rbp   # rbp = &A[i*n]  (row pointer)

	pxor	%xmm2, %xmm2            # sum vector (2 doubles)

	movq	%r13, %rdx
	shrq	$1, %rdx                # rdx = n/2  (pairs)
	movq	%r13, %rcx
	andq	$1, %rcx                # rcx = n%2  (scalar remainder)

	movq	%r14, %rsi              # rsi = x pointer

	testq	%rdx, %rdx
	je	.Lscalar_row

	movq	%rdx, %r10
.Lvec_row:
	movupd	(%rbp), %xmm0
	movupd	(%rsi), %xmm1
	mulpd	%xmm1, %xmm0
	addpd	%xmm0, %xmm2
	addq	$16, %rbp
	addq	$16, %rsi
	decq	%r10
	jnz	.Lvec_row

.Lscalar_row:
	testq	%rcx, %rcx
	je	.Lreduce_row
	movsd	(%rbp), %xmm0
	movsd	(%rsi), %xmm1
	mulsd	%xmm1, %xmm0
	addsd	%xmm0, %xmm2

.Lreduce_row:
	movapd	%xmm2, %xmm3
	unpckhpd %xmm2, %xmm3
	addsd	%xmm3, %xmm2

	movsd	%xmm2, (%rbx)           # store tmp[i]
	addq	$8, %rbx

	incq	%r8
	cmpq	%r12, %r8
	jl	.Lrow_loop

	# ---------------------------------------------------------------
	# Part 2: y[j] = sum_i A[i*n + j] * tmp[i]   for j = 0..n-1
	# ---------------------------------------------------------------

	# Keep track of the row stride in bytes
	lea	(,%r13,8), %r10         # r10 = n*8  (stride in bytes)

	xorq	%r8, %r8                # j = 0
.Lcol_loop:
	# Accumulator in xmm2
	pxor	%xmm2, %xmm2

	# Pointers for column j
	lea	(%r15, %r8, 8), %rbp    # rbp = &A[0*n + j]
	movq	%rbx, %rsi              # rsi = &tmp[0]
	# Negative offset: tmp starts at rbx - m*8 (since we advanced rbx by m*8)
	# Actually let us just subtract: rbx now equals original tmp + m*8
	# Compute &tmp[0]:
	movq	%r12, %rax
	lea	(%rbx, %rax, 8), %rsi   # wrong direction — we need minus.
	# Instead: subtract m*8
	movq	%r12, %rax
	lea	(%rbx, %rax, 8), %rsi
	# Still wrong; fix by subtracting instead of adding
	# Use sub to compute &tmp[0]
	# rbx = original_tmp + m*8, so &tmp[0] = rbx - m*8
	negq	%rax
	lea	(%rbx, %rax, 8), %rsi   # rsi = original tmp base

	movq	%r12, %r11              # r11 = m (loop counter)
	testq	%r11, %r11
	jz	.Lcol_skip

.Lcol_inner:
	movsd	(%rbp), %xmm0
	movsd	(%rsi), %xmm1
	mulsd	%xmm1, %xmm0
	addsd	%xmm0, %xmm2

	addq	%r10, %rbp              # advance to next row, same column
	addq	$8, %rsi                # advance tmp pointer
	decq	%r11
	jnz	.Lcol_inner

.Lcol_skip:
	movsd	%xmm2, (%r9)           # store y[j]
	addq	$8, %r9

	incq	%r8
	cmpq	%r13, %r8
	jl	.Lcol_loop

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
