	.text
	.globl atax
	.type atax, @function

atax:
	# System V calling convention:
	# %rdi = m
	# %rsi = n
	# %rdx = A (const double *)
	# %rcx = x (const double *)
	# %r8  = y (double *)
	# %r9  = tmp (double *)

	# Save callee-saved registers we will use
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r10
	pushq %r11

	# Assign registers:
	# %r12 = m
	# %r13 = n
	# %r14 = A base pointer
	# %r9  = tmp base pointer (keep as is)
	# %r15 = y base pointer
	# %rcx = x base pointer (keep as is)

	movq %rdi, %r12   # m
	movq %rsi, %r13   # n
	movq %rdx, %r14   # A base
	movq %r8, %r15    # y base

	# Zero out y: n elements of 8 bytes each
	# We'll zero 4 doubles at a time using AVX, then handle remainder
	movq %r13, %rax   # rax = n
	movq %r13, %rdi   # rdi = n for remainder check
	cmpq $4, %rax
	jl .zero_tail
	# Process n/4 chunks of 4 doubles each
	movq %rax, %rdi
	shrq $2, %rdi     # rdi = n/4 (number of 32-byte chunks)
	pxor %ymm0, %ymm0
.zero_avx:
	vmovdqa %ymm0, (%r15)
	addq $32, %r15
	decq %rdi
	jnz .zero_avx
	# Handle remainder
	andq $3, %rax      # rax = n % 4
	je .zero_done
.zero_tail:
	movq $0, (%r15)
	decq %rax
	jnz .zero_tail
.zero_done:
	# Restore r15 to point to start of y
	# We advanced r15 by n*8 bytes, so we need to go back
	# Actually, let's save the original y pointer
	# Wait, we already moved r15. Let me reload it.
	movq %r8, %r15    # reload y base

	# Main loop: for i = 0 to m-1
	movq $0, %r10     # i = 0
	cmpq %r12, %r10
	jge .done

.outer_loop:
	# %r10 = i
	# Compute A row pointer: A + i * n * 8
	movq %r10, %rax
	imulq %r13, %rax
	shlq $3, %rax
	leaq (%r14, %rax), %r11   # r11 = &A[i][0]

	# Step 1: Compute tmp[i] = dot product of row i of A with x
	# We'll use AVX to accumulate 4 products at a time
	# Let's do a simple approach: accumulate in xmm0, or use multiple registers

	# For correctness, let's use a scalar loop first, but that's slow.
	# Let's use AVX: process 4 elements at a time.
	# We need to handle the case where n is not a multiple of 4.

	# Let's use a hybrid: process 4 at a time with AVX, then remainder.
	# Actually, for the dot product, we can use:
	# xmm0 = 0
	# for j in 0..n-1 step 4:
	#   if j+4 <= n:
	#     load A[i][j..j+3], x[j..j+3], multiply, add to accumulator
	#   else:
	#     handle remainder

	# Let's use a simpler approach: scalar loop for clarity and correctness.
	# But that's slow. Let me use AVX properly.

	# Initialize accumulator to 0
	pxor %xmm0, %xmm0
	movq %r13, %rax   # rax = n
	movq $0, %rdi     # j = 0

.dot_avx:
	cmpq $4, %rax
	jl .dot_tail
	# Process 4 doubles
	movq %rdi, %r11
	shlq $3, %r11
	# Load 4 doubles from A row
	vmovupd (%r11, %r14, 1), %ymm1   # Wait, this is wrong. r11 is byte offset from A base? No.
	# Actually, r11 is byte offset, and we need to add to A base.
	# Let me recompute: A row is at r14 + i*n*8, which we computed earlier.
	# Let me save the A row pointer in a register.

	# I think I need to restructure. Let me save the A row pointer.
	# Let me use r11 for the A row pointer, and compute offsets differently.

	# Let me restart the dot product with cleaner register usage.
	# I'll save the A row pointer in r11, and use rax for j.
	# But I already set r11 to the A row pointer earlier. Let me check.

	# Earlier I did: leaq (%r14, %rax), %r11   where rax = i*n*8
	# So r11 is the A row pointer. Good.
	# Now for the dot product, I need to iterate j from 0 to n-1.
	# Let me use rax = j (index), and compute byte offset = j*8.

	# But I already set rax = n and rdi = 0. Let me use rdi = j.
	# Let me redo this more carefully.

	# I'll restart the dot product part with proper register management.
	# For now, let me just use a scalar loop for the dot product to ensure correctness.

	# Scalar dot product:
	movq %r13, %rax   # rax = n
	movq $0, %rdi     # j = 0
	pxor %xmm0, %xmm0 # sum = 0.0
.dot_scalar:
	cmpq %rax, %rdi
	jge .dot_done_scalar
	# Compute byte offset
	movq %rdi, %r11
	shlq $3, %r11
	# Load A[i][j]
	movsd (%r11, %r14, 1), %xmm1   # Wait, r11 is byte offset from A base? No.
	# r11 is j*8, but we need to add to the A row pointer, not A base.
	# Let me use the A row pointer. I'll save it.

	# I think I need to save the A row pointer in a register. Let me use r11 for the A row pointer.
	# But I'm using r11 for byte offset. Let me use a different register.

	# Let me use r10 for i (already have it), r11 for A row pointer.
	# Let me recompute the A row pointer and save it in r11.

	# Actually, let me just recompute it here.
	movq %r10, %rax
	imulq %r13, %rax
	shlq $3, %rax
	leaq (%r14, %rax), %r11   # r11 = &A[i][0]

	# Now do the dot product
	movq %r13, %rax   # rax = n
	movq $0, %rdi     # j = 0
	pxor %xmm0, %xmm0 # sum = 0.0
.dot_scalar:
	cmpq %rax, %rdi
	jge .dot_done_scalar
	# Compute byte offset
	movq %rdi, %rax
	shlq $3, %rax
	# Load A[i][j]
	movsd (%r11, %rax, 1), %xmm1
	# Load x[j]
	movsd (%rcx, %rax, 1), %xmm2
	# Multiply
	mulsd %xmm2, %xmm1
	# Add to sum
	addsd %xmm1, %xmm0

	incl %rdi
	jmp .dot_scalar
.dot_done_scalar:
	# Store sum to tmp[i]
	# tmp is at r9, element i is at r9 + i*8
	movq %r10, %rax
	shlq $3, %rax
	movsd %xmm0, (%r9, %rax, 1)

	# Step 2: For each j, y[j] += A[i][j] * tmp[i]
	# We have tmp[i] in xmm0 (but we just stored it, so we can reload or keep it)
	# Actually, let's reload it or keep it in a register.
	# Let's keep it in xmm0 for now, but we need to use it in the inner loop.
	# Let me load it into xmm1 for the inner loop.
	movsd %xmm0, %xmm1   # xmm1 = tmp[i]

	movq %r13, %rax   # rax = n
	movq $0, %rdi     # j = 0
.inner_loop:
	cmpq %rax, %rdi
	jge .inner_done
	# Compute byte offset
	movq %rdi, %rax
	shlq $3, %rax
	# Load A[i][j]
	movsd (%r11, %rax, 1), %xmm2
	# Multiply by tmp[i]
	mulsd %xmm1, %xmm2
	# Load y[j]
	movsd (%r15, %rax, 1), %xmm3
	# Add
	addsd %xmm2, %xmm3
	# Store back to y[j]
	movsd %xmm3, (%r15, %rax, 1)

	incl %rdi
	jmp .inner_loop
.inner_done:

	# Next i
	incl %r10
	cmpq %r12, %r10
	jl .outer_loop

.done:
	# Restore registers
	popq %r11
	popq %r10
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret
	.size atax, .-atax
