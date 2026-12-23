	.text
	.globl	atax
	.type	atax, @function
atax:
	# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
	# rdi = m
	# rsi = n
	# rdx = A
	# rcx = x
	# r8  = y
	# r9  = tmp
	#
	# We need to be careful with the System V calling convention on x86-64 Linux.
	# The first 6 integer/pointer arguments are in rdi, rsi, rdx, rcx, r8, r9.

	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save arguments in callee-saved or other registers for safe use
	movq	%rdi, %r12		# m
	movq	%rsi, %r13		# n
	movq	%rdx, %r14		# A
	movq	%rcx, %r15		# x
	movq	%r8, %rbx		# y
	movq	%r9, %r11		# tmp -- wait, r11 is not callee saved, let me use another register

	# Let me re-plan the register usage:
	# r12 = m
	# r13 = n
	# r14 = A (base pointer)
	# r15 = x (base pointer)
	# rbx = y (base pointer)
	# rbp already saved, so we can use rbp for tmp
	movq	%r9, %r10		# tmp (r10 is callee-saved? No, r10 is not callee-saved in System V)

	# Actually, in the System V AMD64 ABI, the callee-saved registers are: rbx, rbp, r12-r15.
	# So I should only use rbx, rbp, r12, r13, r14, r15 for things I want to preserve across calls (there are no calls here).
	# For local temporaries, I can use rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11.

	# Let me redo:
	# After push, I have:
	movq	%rdi, %r12		# m
	movq	%rsi, %r13		# n
	movq	%rdx, %r14		# A
	movq	%rcx, %r15		# x
	movq	%r8, %rbx		# y
	movq	%r9, %r10		# tmp

	# Step 1: Zero out y[0..n-1]
	# y is in rbx, n is in r13
	movq	$0, %rcx
	jmp	.Lzero_y_done
.Lzero_y_loop:
	movsd	(%rbx,%rcx,8), %xmm0
	# Actually we want to set y[j] = 0.0
	# Let me use a loop with counter
	# Use %rcx as index from 0 to n-1

	# Let me restart the zeroing with a clean approach
	jmp	.Lstart

.Lzero_y_done:
	nop

.Lstart:
	# Zero y[0..n-1]
	# rbx = y, r13 = n
	movq	$0, %rcx
.Lzero_y_loop2:
	testq	%rcx, %r13
	jge	.Lzero_y_end
	movsd	(%rbx,%rcx,8), %xmm0
	movsd	$0.0, %xmm0
	movsd	%xmm0, (%rbx,%rcx,8)
	incl	%rcx
	jmp	.Lzero_y_loop2
.Lzero_y_end:

	# Main loop: for i = 0 to m-1
	movq	$0, %r11		# r11 = i (counter)
.Louter_loop:
	cmpq	%r12, %r11
	jge	.Ldone

	# Compute tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
	# A base is r14, x base is r15
	# tmp base is r10
	# tmp[i] address: r10 + r11*8
	# We'll accumulate in xmm0

	movsd	$0.0, %xmm0		# accumulator for dot product
	movq	$0, %rcx		# j = 0
.Ldot_loop:
	cmpq	%r13, %rcx
	jge	.Ldot_done

	# A[i*n + j] is at r14 + (r11*r13 + rcx)*8
	# x[j] is at r15 + rcx*8

	# Compute offset: (r11 * r13 + rcx) * 8
	movq	%r11, %rax
	imulq	%r13, %rax		# rax = i * n
	addq	%rcx, %rax		# rax = i * n + j
	leaq	(%r14,%rax,8), %rax	# rax = &A[i*n+j]

	movsd	(%rax), %xmm1
	movsd	(%r15,%rcx,8), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incl	%rcx
	jmp	.Ldot_loop
.Ldot_done:
	# Store tmp[i] = xmm0
	movsd	%xmm0, (%r10,%r11,8)

	# Now: for j = 0 to n-1, y[j] += A[i*n+j] * tmp[i]
	# tmp[i] is in xmm0 (still)
	# We need to add A[i*n+j] * tmp[i] to y[j] for each j

	movq	$0, %rcx		# j = 0
.Lupdate_y_loop:
	cmpq	%r13, %rcx
	jge	.Lupdate_y_done

	# A[i*n + j] at r14 + (r11*r13 + rcx)*8
	movq	%r11, %rax
	imulq	%r13, %rax
	addq	%rcx, %rax
	leaq	(%r14,%rax,8), %rax

	movsd	(%rax), %xmm1		# A[i*n+j]
	mulsd	%xmm0, %xmm1		# * tmp[i]
	addsd	(%rbx,%rcx,8), %xmm1	# + y[j]
	movsd	%xmm1, (%rbx,%rcx,8)	# y[j] = xmm1

	incl	%rcx
	jmp	.Lupdate_y_loop
.Lupdate_y_done:

	incl	%r11
	jmp	.Louter_loop
.Ldone:

	# Epilogue
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	atax, .-atax
	.section .note.GNU-stack, "", @progbits
