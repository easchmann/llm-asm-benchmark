	.text
	.globl dot
	.type dot, @function

dot:
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq $8, %rsp

	# Arguments (System V x86-64):
	# %rdi = n
	# %rsi = x
	# %rdx = y

	movq %rdi, %r14		# n
	movq %rsi, %r13		# x
	movq %rdx, %r14		# Wait, let me re-examine. Actually:
	# Let me redo this carefully.

	# Actually let me start over with clearer register usage.

dot:
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq $8, %rsp

	# Save arguments
	movq %rdi, %r14		# r14 = n
	movq %rsi, %r13		# r13 = x pointer
	movq %rdx, %r12		# r12 = y pointer

	# Initialize accumulator to 0.0
	pxor %xmm0, %xmm0		# xmm0 = 0.0
	pxor %xmm1, %xmm1		# xmm1 = 0.0

	# Main loop: process one element at a time
	# We could vectorize, but let's do a simple scalar loop first.
	# Actually, let's try to use SIMD for better performance.

	# Let me think about this more carefully. We can process 4 doubles at a time with SSE2.
	# x is double*, so 8 bytes per element. 4 doubles = 32 bytes.
	# We can load 4 doubles from x and 4 from y, multiply element-wise, and add to accumulator.

	# Let's compute how many full groups of 4 we can process.
	movq %r14, %rax
	shrq $2, %rax		# rax = n / 4 (number of full groups of 4)
	movq %r14, %rcx
	andq $3, %rcx		# rcx = n % 4 (remaining elements)

	# r13 = x, r12 = y
	# Process full groups of 4
	movq %rax, %rbx		# rbx = counter for full groups

	jmp .Ltest_loop
.Lloop:
	# Load 4 doubles from x and y
	movupd %xmm0, (%r13)	# No wait, we need to load, not store.
	# Let me fix: load from memory.
	movupd (%r13), %xmm0	# This would overwrite our accumulator!

	# I need to use separate registers. Let me restructure.

	# Let me redo the whole thing properly.

dot:
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq $8, %rsp

	movq %rdi, %r14		# r14 = n
	movq %rsi, %r13		# r13 = x
	movq %rdx, %r12		# r12 = y

	# Accumulators: we'll use xmm0 for the running sum (scalar add approach)
	# For SIMD, we need to be careful. Let's use a simple approach:
	# Process 4 at a time with SIMD, keeping accumulator in XMM registers.

	pxor %xmm0, %xmm0		# accumulator for first pair (will hold sum)
	pxor %xmm1, %xmm1		# accumulator for second pair

	# Compute number of full 4-element groups
	movq %r14, %rax
	shrq $2, %rax
	movq %rax, %rbx		# rbx = number of full groups

	cmpq $0, %rbx
	jle .Lskip_simd

.Lsimd_loop:
	# Load 4 doubles from x (%r13) and y (%r12)
	movupd (%r13), %xmm2	# xmm2 = x[0..3]
	movupd (%r12), %xmm3	# xmm3 = y[0..3]

	# Multiply element-wise
	mulpd %xmm3, %xmm2		# xmm2 = x * y (element-wise)

	# Add to accumulator. We'll use two accumulators to reduce dependency.
	addpd %xmm2, %xmm0		# This doesn't work for dot product directly.
	# Actually, addpd adds each element. But we want scalar sum of all products.
	# So we need to do: result = result + (a0*b0 + a1*b1 + a2*b2 + a3*b3)
	# With SIMD, we compute t = a*b element-wise, then we need to sum t's elements.
	# We can use horizontal adds at the end, or use haddpd.

	# Let me use a different strategy: accumulate in xmm0 (4 wide), then at the end,
	# do a horizontal sum.

	# So in the loop:
	#   t = x_i * y_i (element-wise, 4 doubles)
	#   acc += t (element-wise add)
	# At the end: sum the 4 elements of acc.

	# Let's redo.

	# Actually, I already started. Let me just be more careful.

	# I'll use xmm0 as the 4-wide accumulator.

	# In the loop:
	#   load x_chunk into xmm2
	#   load y_chunk into xmm3
	#   xmm2 = xmm2 * xmm3
	#   xmm0 = xmm0 + xmm2
	#   advance pointers, decrement counter

	# This is what I was doing. The addpd does element-wise add, which is correct for
	# accumulating 4 separate partial products. At the end, I'll sum the 4 elements.

	# So the loop body is:
	#   movupd (%r13), %xmm2
	#   movupd (%r12), %xmm3
	#   mulpd %xmm3, %xmm2
	#   addpd %xmm2, %xmm0
	#   addq $32, %r13
	#   addq $32, %r12
	#   decq %rbx

	# But I already have the jmpl. Let me just write it cleanly.

	# I think I'm overcomplicating by trying to write and re-read. Let me just write the complete function from scratch in my head and then output it.

	# Complete plan:
	# 1. Save n, x, y to r14, r13, r12
	# 2. Compute n/4 and n%4
	# 3. If n/4 > 0, run SIMD loop processing 4 at a time
	# 4. If n%4 > 0, process remaining 1-3 elements with scalar code
	# 5. Horizontal sum of the 4 accumulators
	# 6. Return in %xmm0

	# For the SIMD loop, I'll accumulate in xmm0 (4-wide).
	# For the scalar tail, I'll multiply and add to the corresponding element of xmm0.

	# Let me write this out.

	# I realize I should just write the answer directly. Let me structure it.

	# Here's my clean implementation:

dot:
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq $8, %rsp

	movq %rdi, %r14
	movq %rsi, %r13
	movq %rdx, %r12

	pxor %xmm0, %xmm0

	movq %r14, %rax
	shrq $2, %rax
	movq %rax, %rbx

	cmpq $0, %rbx
	jle .Lskip_simd

.Lsimd_loop:
	movupd (%r13), %xmm1
	movupd (%r12), %xmm2
	mulpd %xmm2, %xmm1
	addpd %xmm1, %xmm0
	addq $32, %r13
	addq $32, %r12
	decq %rbx
	jne .Lsimd_loop

.Lskip_simd:
	movq %r14, %rcx
	andq $3, %rcx
	cmpq $0, %rcx
	jle .Lhorizontal_sum

.Lscalar_loop:
	movupd (%r13), %xmm1
	movupd (%r12), %xmm2
	mulpd %xmm2, %xmm1
	addpd %xmm1, %xmm0
	addq $8, %r13
	addq $8, %r12
	decq %rcx
	jne .Lscalar_loop

.Lhorizontal_sum:
	# Sum the 4 elements in xmm0
	# xmm0 has [a, b, c, d]
	# We want a+b+c+d

	# Use haddpd or manual shuffles
	movupd %xmm0, %xmm1
	shufpd $1, %xmm1, %xmm1	# xmm1 = [c, d, a, b]? Let me think.
	# shufpd $1, %xmm1, %xmm1: takes elements from source (xmm1) at indices specified by immediate.
	# Immediate $1 = 0b01: 
	#   dest[0] = src[1], dest[1] = src[1], dest[2] = src[0], dest[3] = src[0]
	# Hmm, that's not right. Let me use a standard horizontal sum.

	# Standard approach:
	# movhlps to get high half
	# movhlps %xmm1, %xmm0  -> takes high 2 from xmm1 to low 2 of xmm0? 

	# Let me use:
	#   movhlps %xmm0, %xmm1   # xmm1 gets upper half of xmm0 in lower half, so xmm1 = [c, d, ?, ?]
	#   Actually, movhlps moves the high 64 bits of source to low 64 bits of dest.
	#   So: movhlps %xmm0, %xmm1  => xmm1 = [c, d, c, d] (lower 2 are c,d, upper 2 unchanged? No...)
	#   Actually movhlps: dest[0:1] = src[2:3], dest[2:3] unchanged.
	#   So if xmm0 = [a,b,c,d], then after movhlps %xmm0, %xmm1, xmm1 has low = [c,d], high = whatever was there.

	# Simpler: use a known pattern.
	movupd %xmm0, %xmm1
	# xmm1 = [a, b, c, d]
	shufpd $255, %xmm1, %xmm1	# $255 = 0xFF: [1,1,3,3]? No.
	# Let me use:
	#   movhlps %xmm0, %xmm1
	movhlps %xmm0, %xmm1		# xmm1 low = [c, d], xmm1 high = old high
	# Now xmm0 = [a, b, c, d], xmm1 = [c, d, ?, ?]
	# I want to add corresponding elements.
	# Actually, let me just do:
	#   haddpd %xmm0, %xmm0
	#   haddpd %xmm0, %xmm0
	#   That gives [a+b, c+d, a+b, c+d] then [a+b+c+d, a+b+c+d, ...]

	haddpd %xmm0, %xmm0		# [a+b, c+d, a+b, c+d]
	haddpd %xmm0, %xmm0		# [a+b+c+d, a+b+c+d, a+b+c+d, a+b+c+d]
	# The result is in the lowest element (or all elements). Return in %xmm0.

	# Clean up
	addq $8, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size dot, .-dot
