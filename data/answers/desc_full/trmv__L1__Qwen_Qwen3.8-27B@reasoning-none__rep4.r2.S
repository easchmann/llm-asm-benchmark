	.text
	.globl trmv
	.type trmv, @function

trmv:
	# void trmv(long n, const double *L, const double *x, double *y)
	# System V AMD64 ABI:
	#   rdi = n
	#   rsi = L (const double *)
	#   rdx = x (const double *)
	#   rcx = y (double *)

	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	# Save arguments in callee-saved registers for easy access
	movq	%rdi, %r14		# r14 = n
	movq	%rsi, %r12		# r12 = L
	movq	%rdx, %rbx		# rbx = x
	# rcx = y (keep in rcx, it's caller-saved but we don't overwrite it yet)

	# Outer loop: i from 0 to n-1
	movq	$0, %r13			# r13 = i
	cmpq	%r14, %r13		# if i >= n, done
	jge	.Ldone

.Louter_loop:
	# For row i:
	# y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]

	# Compute base address of row i in L: L + i * n
	movq	%r13, %rax
	imulq	%r14, %rax		# rax = i * n
	addq	%r12, %rax		# rax = &L[i][0]

	# Initialize accumulator to 0
	pxor	%xmm0, %xmm0		# xmm0 = 0.0

	# Inner loop: j from 0 to i
	movq	$0, %r12			# r12 = j  (temporarily repurpose r12)
	movq	%rsi, %r12		# restore L to r12? No, we need j. Let's use a different register.

	# Actually, let's use:
	#   r13 = i
	#   r14 = n
	#   r12 = L
	#   rbx = x
	#   rcx = y
	#   rax = &L[i][0]
	# We need a register for j. Let's use r11? No, r11 is caller-saved and not pushed.
	# Let's just use the stack or reuse. Actually, we can use eax/edx etc. but let's be careful.

	# Let me restart the register usage more carefully.

	# I'll use:
	#   r14 = n
	#   r12 = L
	#   rbx = x
	#   rcx = y
	#   r13 = i
	#   rax = &L[i][0]
	#   For j, I'll use r11 (caller-saved, not pushed, but we don't care since we're not calling anything)

	movq	$0, %r11			# r11 = j
	cmpq	%r13, %r11		# if j > i, skip inner
	jg	.Linner_done

.Linner_loop:
	# Load L[i*n + j]
	movsd	(%rax, %r11, 8), %xmm1
	# Load x[j]
	movsd	(%rbx, %r11, 8), %xmm2
	# Multiply and accumulate
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incq	%r11
	cmpq	%r13, %r11
	jle	.Linner_loop

.Linner_done:
	# Store y[i] = xmm0
	movsd	%xmm0, (%rcx, %r13, 8)

	# Next row
	incq	%r13
	cmpq	%r14, %r13
	jl	.Louter_loop

.Ldone:
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	movq	%rbp, %rsp
	popq	%rbp
	ret

	.size trmv, .-trmv
