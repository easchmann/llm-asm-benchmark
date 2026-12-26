	.section .text
	.globl bicg
	.type bicg, @function

bicg:
	# System V AMD64 calling convention:
	# %rdi = m
	# %rsi = n
	# %rdx = A (const double*, n x m row-major)
	# %rcx = s (double*, m elements, output)
	# %r8  = q (double*, n elements, output)
	# %r9  = p (const double*, m elements)
	# 7th arg: r (const double*, n elements) is at 8(%rsp)

	# Prologue: save callee-saved registers
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Load arguments into callee-saved registers
	movq	8(%rbp), %r15		# r15 = r
	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %r14		# r14 = A
	movq	%rcx, %rbx		# rbx = s
	movq	%r8, %r11		# r11 = q
	movq	%r9, %r10		# r10 = p

	# Step 1: Zero out s[0..m-1]
	# s is at rbx, m doubles
	movq	%r12, %rcx		# rcx = m (number of doubles to zero)
	movq	%rbx, %rdi		# rdi = pointer to s
	xorpd	%xmm0, %xmm0		# xmm0 = 0.0
	# Loop to zero s
.Lzero_loop:
	movapd	%xmm0, (%rdi)		# store 0.0
	addq	$8, %rdi
	decq	%rcx
	jne	.Lzero_loop

	# Step 2: Main loop over rows i = 0 to n-1
	movq	$0, %rax		# rax = i (row index)

.Lrow_loop:
	cmpq	%r13, %rax		# if i >= n, exit
	jge	.Ldone

	# Compute row pointer: &A[i][0] = A + i * m * 8
	movq	%rax, %rdx
	imulq	%r12, %rdx		# rdx = i * m
	leaq	(%r14, %rdx, 8), %rdx	# rdx = &A[i][0]

	# Load r[i]
	movsd	(%r15, %rax, 8), %xmm1	# xmm1 = r[i]
	movapd	%xmm1, %xmm3		# xmm3 = r[i] (keep a copy)

	# Initialize accumulator for q[i]
	pxor	%xmm2, %xmm2		# xmm2 = 0.0

	# Inner loop over columns j = 0 to m-1
	movq	$0, %rcx		# rcx = j

.Lcol_loop:
	# Load A[i][j] and p[j]
	movsd	(%rdx, %rcx, 8), %xmm4	# xmm4 = A[i][j]
	movsd	(%r10, %rcx, 8), %xmm5	# xmm5 = p[j]

	# q_sum += A[i][j] * p[j]
	mulsd	%xmm4, %xmm5		# xmm5 = A[i][j] * p[j]
	addsd	%xmm5, %xmm2		# xmm2 += A[i][j] * p[j]

	# s[j] += r[i] * A[i][j]
	mulsd	%xmm3, %xmm4		# xmm4 = r[i] * A[i][j]
	movsd	(%rbx, %rcx, 8), %xmm5	# xmm5 = s[j]
	addsd	%xmm4, %xmm5		# xmm5 = s[j] + r[i] * A[i][j]
	movsd	%xmm5, (%rbx, %rcx, 8)	# s[j] = xmm5

	# Next column
	incq	%rcx
	cmpq	%r12, %rcx		# if j < m, continue
	jne	.Lcol_loop

	# Store q[i]
	movsd	%xmm2, (%r11, %rax, 8)	# q[i] = q_sum

	# Next row
	addq	$1, %rax
	jmp	.Lrow_loop

.Ldone:
	# Epilogue: restore callee-saved registers
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size bicg, .-bicg
	.section .note.GNU-stack, "", @progbits
