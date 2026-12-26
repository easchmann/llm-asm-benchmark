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
	vpxor %ymm0, %ymm0
.zero_avx:
	vmovdqu %ymm0, (%r15)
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
	# Process 4 elements at a time, handle remainder

	vpxor %ymm0, %ymm0   # accumulator for 4 doubles

	movq %r13, %rax   # rax = n
	movq $0, %rdi     # j = 0

.dot_avx_loop:
	cmpq $4, %rax
	jl .dot_tail

	# Load 4 doubles from A row starting at offset rdi*8
	# rdi is the current element index
	# byte offset = rdi * 8

	movq %rdi, %r8    # save j
	shlq $3, %r8      # byte offset

	# Load A[i][j..j+3]
	vmovupd (%r11, %r8), %ymm1

	# Load x[j..j+3]
	vmovupd (%rcx, %r8), %ymm2

	# Multiply
	vmulpd %ymm2, %ymm1, %ymm1

	# Add to accumulator
	vaddpd %ymm1, %ymm0, %ymm0

	# Increment j by 4, decrement n by 4
	addq $4, %rdi
	subq $4, %rax
	jmp .dot_avx_loop

.dot_tail:
	# Handle remainder: rax elements left (0 to 3)
	cmpq $0, %rax
	je .dot_done

	# Process remaining elements one by one
	# For each remaining element at position rdi
.dot_scalar:
	cmpq $0, %rax
	je .dot_done

	movq %rdi, %r8    # byte offset
	shlq $3, %r8

	movsd (%r11, %r8), %ymm1
	movsd (%rcx, %r8), %ymm2
	vmulpd %ymm2, %ymm1, %ymm1
	vaddpd %ymm1, %ymm0, %ymm0

	addq $1, %rdi
	decq %rax
	jmp .dot_scalar

.dot_done:
	# Now ymm0 has 4 partial sums. We need to reduce to a scalar.
	# First, reduce 4 elements to 2
	vextractf128 $1, %ymm0, %xmm1
	vaddpd %xmm1, %xmm0, %xmm0

	# Now xmm0 has 2 elements. Reduce to 1.
	# Get the high 64-bit element
	movsd 8, %xmm1    # high double of xmm0? Actually, movsd with immediate doesn't work that way.
	# Let's use a different approach: shuffle and add.
	# Actually, let's do:
	# movhlps or shufps
	vshufpd $1, %xmm0, %xmm0, %xmm1  # xmm1 = [elem1, elem0]
	vaddpd %xmm1, %xmm0, %xmm0       # xmm0 = [elem0+elem1, elem0+elem1]

	# The scalar sum is in the low 64 bits of xmm0
	# Store to tmp[i]
	movq %r10, %rax
	shlq $3, %rax
	movsd %xmm0, (%r9, %rax)

	# Load tmp[i] for the next step
	movsd (%r9, %rax), %xmm1   # xmm1 = tmp[i]

	# Step 2: For each j, y[j] += A[i][j] * tmp[i]
	# Process 4 at a time with AVX

	movq %r13, %rax   # rax = n
	movq $0, %rdi     # j = 0

.inner_avx_loop:
	cmpq $4, %rax
	jl .inner_tail

	movq %rdi, %r8    # byte offset
	shlq $3, %r8

	# Load A[i][j..j+3]
	vmovupd (%r11, %r8), %ymm2

	# Load y[j..j+3]
	vmovupd (%r15, %r8), %ymm3

	# Broadcast tmp[i] to ymm4? We have tmp[i] in xmm1.
	# We need to multiply each element of A by tmp[i].
	# Create a ymm register with tmp[i] in all 4 lanes.
	vbroadcastsd %xmm1, %ymm4

	# Multiply A[i][j..j+3] by tmp[i]
	vmulpd %ymm4, %ymm2, %ymm2

	# Add to y
	vaddpd %ymm2, %ymm3, %ymm3

	# Store back to y
	vmovupd %ymm3, (%r15, %r8)

	addq $4, %rdi
	subq $4, %rax
	jmp .inner_avx_loop

.inner_tail:
	# Handle remainder
	cmpq $0, %rax
	je .inner_done

.inner_scalar:
	cmpq $0, %rax
	je .inner_done

	movq %rdi, %r8
	shlq $3, %r8

	movsd (%r11, %r8), %ymm2
	vbroadcastsd %xmm1, %ymm4
	vmulpd %ymm4, %ymm2, %ymm2

	movsd (%r15, %r8), %ymm3
	vaddpd %ymm2, %ymm3, %ymm3
	movsd %ymm3, (%r15, %r8)

	addq $1, %rdi
	decq %rax
	jmp .inner_scalar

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
