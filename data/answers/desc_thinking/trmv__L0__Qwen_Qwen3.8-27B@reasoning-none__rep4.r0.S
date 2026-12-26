	.text
	.globl trmv
	.type trmv, @function

trmv:
	# System V x86-64 calling convention:
	#   rdi = n
	#   rsi = L (const double*)
	#   rdx = x (const double*)
	#   rcx = y (double*)
	
	# Save callee-saved registers we will use: rbx, r12, r13, r14, r15
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	movq	%rdi, %rbx     # n
	movq	%rsi, %r12     # L
	movq	%rdx, %r13     # x
	movq	%rcx, %r14     # y
	
	# If n == 0, just return (though n >= 1 per spec, handle gracefully)
	testq	%rbx, %rbx
	je	.L_end
	
	# We will iterate i from 0 to n-1.
	# For each i, y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]
	
	# r15 = i (loop variable)
	movq	$0, %r15
	
.L_loop_i:
	# Compute row pointer: L + i*n
	# We need to compute i * n for the offset into L
	movq	%rbx, %r11
	imulq	%r15, %r11    # r11 = i * n
	leaq	(%r12, %r11, 8), %r10  # r10 = &L[i*n] (start of row i)
	
	# Initialize y[i] = 0.0
	movsd	$0.0, %xmm0
	# Actually, let's use a cleaner zero:
	# We'll accumulate in xmm0
	movq	$0, %rax
	movq	%rax, %xmm0
	
	# Now loop j from 0 to i
	movq	$0, %r8        # j = 0
	
.L_loop_j:
	# Check if j > i, if so break
	cmpq	%r15, %r8
	jg	.L_done_j
	
	# Load L[i*n + j] = *(r10 + j*8)
	leaq	(%r10, %r8, 8), %r9
	movsd	(%r9), %xmm1
	
	# Load x[j]
	leaq	(%r13, %r8, 8), %r9
	movsd	(%r9), %xmm2
	
	# Multiply
	mulsd	%xmm2, %xmm1
	
	# Add to accumulator
	addsd	%xmm1, %xmm0
	
	# j++
	addq	$1, %r8
	jmp	.L_loop_j
	
.L_done_j:
	# Store y[i] = xmm0
	leaq	(%r14, %r15, 8), %r9
	movsd	%xmm0, (%r9)
	
	# i++
	addq	$1, %r15
	cmpq	%rbx, %r15
	jl	.L_loop_i
	
.L_end:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	
	.size trmv, .-trmv
