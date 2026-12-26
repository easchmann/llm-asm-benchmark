	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	movq	%rdi, %rcx    # n
	movq	%rsi, %rax    # x pointer
	# Load x pointer into rax
	movq	%rsi, %rax
	# sse register for accumulator: use xmm0 for s
	# We'll process elements. Since n is at least 1.
	# Use a loop with vector operations.
	# Let's use 4 doubles per iteration (32 bytes) with SSE/AVX.
	# But to keep it simpler and correct, let's do a scalar-ish loop
	# that's still efficient. Actually, let's do vectorized.
	
	# Initialize s = 0.0 in xmm0
	pxor	%xmm0, %xmm0
	
	# We'll use a counter in rcx (n)
	# Use rax as pointer to x
	
	# Process 4 elements at a time using AVX/SSE2
	# Since we can use SSE2/AVX/AVX2, let's use 256-bit operations for 4 doubles.
	
	# Let's use ymm registers for 4 doubles at a time.
	# ymm0 = s (accumulator), but we need to add x[i]^2 to s.
	# Actually, let's think differently: accumulate sum of squares in ymm0?
	# But we need a single scalar result. Let's accumulate in a vector and sum at end.
	
	# Alternative: Use SSE2 to process 2 doubles at a time.
	# Let's do that for clarity.
	
	# Save registers we'll clobber
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	# Save xmm registers we use? Under System V, xmm0-xmm15 are caller-saved.
	# We only need to preserve general-purpose callee-saved regs.
	
	movq	%rdi, %rcx    # n
	movq	%rsi, %rax    # x
	
	pxor	%xmm0, %xmm0    # s = 0
	
	# Loop: process elements
.Lloop:
	# If n is small, we could unroll, but let's just loop one at a time for simplicity?
	# No, let's do a simple loop that loads one double at a time.
	# For better performance, we could vectorize, but correctness first.
	
	cmpq	$0, %rcx
	jle	.Lend_loop
	
	# Load x[i]
	movsd	(%rax), %xmm1
	# Multiply: x[i] * x[i]
	mulsd	%xmm1, %xmm1
	# Add to s
	addsd	%xmm1, %xmm0
	# Advance pointer
	addq	$8, %rax
	# Decrement n
	decq	%rcx
	jmp	.Lloop
	
.Lend_loop:
	# Now compute sqrt of s
	sqrtsd	%xmm0, %xmm0
	
	# Return in xmm0
	# Restore registers
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
	
	.size	nrm2, .-nrm2
	.section .note.GNU-stack, "", @progbits
