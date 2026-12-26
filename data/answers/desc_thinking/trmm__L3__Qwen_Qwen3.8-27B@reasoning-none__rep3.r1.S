	.text
	.globl trmm
	.type trmm, @function

trmm:
	# System V ABI:
	# arg1 (rdi): m
	# arg2 (rsi): n
	# arg3 (rdx): alpha (x87 stack? No, in x86-64 Linux, doubles are passed in SSE registers)
	# Actually, for C++ or C, double is passed in xmm0 for the 3rd argument
	# arg4 (rcx): A
	# arg5 (r8): B

	# Save callee-saved registers we plan to use
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Load arguments
	movq	%rdi, %r12		# m
	movq	%rsi, %r13		# n
	movq	%rcx, %r14		# A
	movq	%r8,  %r15		# B
	movsd	%xmm0, %xmm7		# alpha (save it, we'll use xmm0 for other things)

	# If m == 0 or n == 0, just return (though problem says at least 1)
	cmpq	$0, %r12
	jle	.Lcleanup
	cmpq	$0, %r13
	jle	.Lcleanup

	# We'll iterate over each column j of B
	# For each column j:
	#   For each row i from 0 to m-1:
	#     B[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])

	movq	$0, %r10		# j = 0

.Louter_loop:
	cmpq	%r13, %r10
	jge	.Lcleanup

	# Process column j = %r10
	movq	$0, %r11		# i = 0

.Linner_loop_start:
	cmpq	%r12, %r11
	jge	.Lnext_col

	# Compute B[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
	# Start with B[i][j]
	movq	%r11, %rax
	imulq	%r13, %rax		# rax = i * n
	addq	%r10, %rax		# rax = i * n + j
	leaq	(%r15, %rax, 1), %rax	# rax = &B[i][j]
	movsd	(%rax), %xmm1		# xmm1 = B[i][j]

	# Add sum_{k=i+1}^{m-1} A[k][i] * B[k][j]
	movq	%r11, %rbx
	addq	$1, %rbx		# k = i+1
	cmpq	%r12, %rbx
	jge	.Lcompute_row_done

.Lsum_loop:
	# k is in %rbx
	# A[k][i] is at A + k*m + i
	movq	%rbx, %rcx
	imulq	%r12, %rcx		# rcx = k * m
	addq	%r11, %rcx		# rcx = k * m + i
	leaq	(%r14, %rcx, 1), %rcx	# rcx = &A[k][i]
	movsd	(%rcx), %xmm2		# xmm2 = A[k][i]

	# B[k][j] is at B + k*n + j
	movq	%rbx, %rax
	imulq	%r13, %rax		# rax = k * n
	addq	%r10, %rax		# rax = k * n + j
	leaq	(%r15, %rax, 1), %rax	# rax = &B[k][j]
	movsd	(%rax), %xmm3		# xmm3 = B[k][j]

	mulsd	%xmm3, %xmm2		# xmm2 = A[k][i] * B[k][j]
	addsd	%xmm2, %xmm1		# xmm1 += A[k][i] * B[k][j]

	addq	$1, %rbx
	cmpq	%r12, %rbx
	jl	.Lsum_loop

.Lcompute_row_done:
	# Multiply by alpha
	mulsd	%xmm7, %xmm1		# xmm1 = alpha * (sum)

	# Store back to B[i][j]
	# Recompute B[i][j] address
	movq	%r11, %rax
	imulq	%r13, %rax		# rax = i * n
	addq	%r10, %rax		# rax = i * n + j
	leaq	(%r15, %rax, 1), %rax	# rax = &B[i][j]
	movsd	%xmm1, (%rax)

	# Next row i
	addq	$1, %r11
	cmpq	%r12, %r11
	jl	.Linner_loop_start

.Lnext_col:
	addq	$1, %r10
	jmp	.Louter_loop

.Lcleanup:
	# Restore callee-saved registers
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret

	.size trmm, .-trmm

	.section .note.GNU-stack,"",@progbits
