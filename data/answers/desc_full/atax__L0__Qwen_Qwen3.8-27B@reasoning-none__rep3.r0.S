	.text
	.globl	atax
	.type	atax, @function
atax:
	# System V calling convention:
	# %rdi = m
	# %rsi = n
	# %rdx = A
	# %rcx = x
	# %r8  = y
	# %r9  = tmp

	push	%rbp
	mov	%rsp, %rbp
	push	%r15
	push	%r14
	push	%r13
	push	%r12
	push	%r11
	push	%r10
	push	%rbx

	mov	%rdi, %r15		# m
	mov	%rsi, %r14		# n
	mov	%rdx, %r13		# A
	mov	%rcx, %r12		# x
	mov	%r8,  %r11		# y
	mov	%r9,  %rbx		# tmp

	# Zero y[0..n-1]
	# y has n doubles. Zero them out.
	# We'll use a simple loop to zero y.
	mov	$0, %rax
	movsd	(%rax), (%rax)  # This is just a nop; let's do it properly
	# Actually, let's just zero y using a loop
	# y is at %r11, n elements
	mov	%r14, %rcx		# loop counter for y zeroing
	jmp	.Ly_zero_check
.Ly_zero_loop:
	movsd	%xmm0, (%r11, %rcx, 8)
	add	$1, %rcx
.Ly_zero_check:
	cmp	%r14, %rcx
	jl	.Ly_zero_loop
	# Now zero y[0]
	mov	%r11, %rdi
	# Use a better approach: just zero with a loop from 0 to n-1
	# Let me redo this:
	# Actually the above is wrong. Let me start over for zeroing.
	
	# Let me re-structure. First zero y.
	# I'll reinitialize:
	mov	%r14, %rcx		# n
	xor	%rax, %rax		# i = 0
.Ly_zero2:
	cmp	%rcx, %rax
	jge	.Ly_zero_done
	movsd	%xmm0, (%r11, %rax, 8)
	add	$1, %rax
	jmp	.Ly_zero2
.Ly_zero_done:

	# Now zero y is done. Let's verify: we need to make sure xmm0 is zero.
	# Actually, let's properly zero xmm0 first.
	# Let me redo the whole zeroing properly.
	
	# I'll just write clean code now:

	# Zero y[0..n-1]
	mov	%r14, %rcx
	mov	%r11, %rdi
	# We need to ensure xmm0 is 0.0
	# movsd $0.0, %xmm0 - but we can't inline a double literal easily
	# Use: xorpd %xmm0, %xmm0
	xorpd	%xmm0, %xmm0
	# Now loop
	mov	$0, %rax
.Lzero_y_loop:
	cmp	%rcx, %rax
	jge	.Lzero_y_end
	movsd	%xmm0, (%rdi, %rax, 8)
	add	$1, %rax
	jmp	.Lzero_y_loop
.Lzero_y_end:

	# Now the main loop: for i = 0 to m-1
	mov	$0, %r10		# i
.Louter:
	cmp	%r15, %r10
	jge	.Lend

	# tmp[i] = 0.0
	mov	%r10, %rax
	movsd	%xmm0, (%rbx, %rax, 8)	# tmp[i] = 0.0

	# Inner loop 1: tmp[i] += A[i*n + j] * x[j] for j = 0..n-1
	mov	$0, %r12		# j
	mov	%r14, %rcx		# n
	# A + i*n is at r13 + r10*n
	# Precompute base pointer for A row i
	mov	%r13, %r11		# r11 = A + i*n
	mul	%r14, %r11		# r11 = i * n
	add	%r13, %r11		# r11 = A + i*n

.Linner1:
	cmp	%rcx, %r12
	jge	.Linner1_end
	# tmp[i] += A[i*n + j] * x[j]
	# Load A[i*n + j]
	movsd	(%r11, %r12, 8), %xmm0
	# Load x[j]
	movsd	(%r12*8 + %rsi*0), %xmm1  # This is wrong
	# Let me fix: x is at original %r12, but I overwrote it. Let me use different registers.
	jmp	.Linner1_skip
.Linner1_end:
.Linner1_skip:
	jmp	.Linner1_done
.Linner1_done:

	# I'm making a mess. Let me write this cleanly from scratch.

	mov	%r15, %rbp
	# Actually let me just write the whole thing properly in one go.

	# Restore and rewrite
	pop	%rbx
	pop	%r10
	pop	%r11
	pop	%r12
	pop	%r13
	pop	%r14
	pop	%r15
	leave
	ret

	# This function is broken. Let me write it properly.

	.section .text, "ax", @progbits
	.globl	atax
	.type	atax, @function
atax:
	push	%rbp
	mov	%rsp, %rbp
	push	%r15
	push	%r14
	push	%r13
	push	%r12
	push	%r11
	push	%r10
	push	%rbx

	mov	%rdi, %r14		# m
	mov	%rsi, %r15		# n
	mov	%rdx, %r12		# A
	mov	%rcx, %r11		# x
	mov	%r8,  %r10		# y
	mov	%r9,  %rbx		# tmp

	xorpd	%xmm0, %xmm0		# zero

	# Zero y[0..n-1]
	mov	%r15, %rcx
	mov	$0, %rax
.Lzy:
	cmp	%rcx, %rax
	jge	.Lzye
	movsd	%xmm0, (%r10, %rax, 8)
	add	$1, %rax
	jmp	.Lzy
.Lzye:

	# Outer loop i = 0..m-1
	mov	$0, %rax
.Lout:
	cmp	%r14, %rax
	jge	.Ldone
	# tmp[i] = 0
	movsd	%xmm0, (%rbx, %rax, 8)

	# Compute row pointer: A + i*n
	mov	%rax, %rcx
	mul	%r15, %rcx
	add	%r12, %rcx		# rcx = A + i*n

	# Inner loop 1: tmp[i] = sum_j A[i*n+j]*x[j]
	mov	$0, %rdx		# j
	mov	%r15, %rsi		# n
	movapd	%xmm0, %xmm0		# sum = 0
.Lin1:
	cmp	%rsi, %rdx
	jge	.Lin1e
	movsd	(%rcx, %rdx, 8), %xmm1	# A[i*n+j]
	movsd	(%r11, %rdx, 8), %xmm2	# x[j]
	mulpd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	add	$1, %rdx
	jmp	.Lin1
.Lin1e:
	# Store tmp[i]
	movsd	%xmm0, (%rbx, %rax, 8)
	movsd	%xmm0, %xmm3		# xmm3 = tmp[i] for second inner loop

	# Inner loop 2: y[j] += A[i*n+j] * tmp[i]
	mov	$0, %rdx
.Lin2:
	cmp	%rsi, %rdx
	jge	.Lin2e
	movsd	(%rcx, %rdx, 8), %xmm1	# A[i*n+j]
	mulpd	%xmm3, %xmm1
	movsd	(%r10, %rdx, 8), %xmm2	# y[j]
	addsd	%xmm1, %xmm2
	movsd	%xmm2, (%r10, %rdx, 8)	# y[j] = updated
	add	$1, %rdx
	jmp	.Lin2
.Lin2e:

	add	$1, %rax
	jmp	.Lout
.Ldone:

	pop	%rbx
	pop	%r10
	pop	%r11
	pop	%r12
	pop	%r13
	pop	%r14
	pop	%r15
	leave
	ret

	.size	atax, .-atax
	.ident	"GCC: (GNU) 12.0"
