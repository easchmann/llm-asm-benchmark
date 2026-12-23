	.section .text
	.globl trmv
	.type trmv, @function
trmv:
	# System V AMD64 ABI:
	# %rdi = n
	# %rsi = L
	# %rdx = x
	# %rcx = y
	#
	# We need to compute:
	# for i in 0..n-1:
	#   y[i] = sum_{j=0..i} L[i*n+j] * x[j]
	#
	# Since n is runtime, we can't use unroll factors that assume specific n.
	# We'll use a simple loop structure with SSE2/AVX.
	#
	# Strategy: outer loop over i, inner loop over j.
	# For each i, we load a row segment of L and multiply by x[0..i].
	#
	# We can vectorize the inner dot product when i is large enough.
	# For small i, we just do scalar or small SIMD.
	#
	# Let's keep it simple: use scalar for the inner loop but load from L and x.
	# Actually, let's try to use SSE2 for the inner dot product when possible.
	#
	# But to keep things straightforward and correct for all n, let's do:
	# - Outer loop: i from 0 to n-1
	# - Inner: accumulate sum over j=0..i of L[i*n+j]*x[j]
	#
	# We'll use AVX2 for vectorized dot products when the remaining length is at least 4 doubles.
	
	push %rbp
	mov %rsp, %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	# Save xmm registers we'll clobber (we need to preserve ymm0-15? No, only the ones we use)
	# In System V ABI, caller-saved registers include all xmm registers.
	# We'll save the ones we use.
	sub $0x20, %rsp
	# Let's use: %r12 = n, %r13 = L, %r14 = x, %r15 = y
	mov %rdi, %r12
	mov %rsi, %r13
	mov %rdx, %r14
	mov %rcx, %r15
	
	# Check if n == 0, return early
	cmp $0, %r12
	je .Ldone
	
	mov $0, %rax  # i = 0
	
.Louter_loop:
	cmp %r12, %rax
	jge .Ldone
	# i is in %rax
	# Compute pointer to row i of L: L + i*n
	mov %r12, %rcx
	imul %rax, %rcx
	leaq (%r13,%rcx,8), %rbx  # rbx = &L[i*n]
	
	# Initialize accumulator for y[i]
	vxorpd %ymm0, %ymm0, %ymm0
	vxorpd %ymm1, %ymm1, %ymm1
	vxorpd %ymm2, %ymm2, %ymm2
	vxorpd %ymm3, %ymm3, %ymm3
	# We'll use ymm0-3 for 4-wide accumulation? Actually, let's use a different approach.
	# Let's use scalar for small i and vectorized for larger i.
	
	# Number of elements in inner loop: i+1
	movq %rax, %rcx
	incq %rcx  # rcx = i+1 = number of terms
	
	# We'll process in chunks of 4 using AVX2 (4 doubles per ymm register)
	# But we need to be careful: the inner loop multiplies L[i*n+j] * x[j]
	# and sums them.
	
	# Let's use a simple approach: iterate j from 0 to i, using scalar FMA if available
	# or just multiply-add.
	
	# Actually, let's use a loop with vectorized loads when possible.
	# For simplicity and correctness, let's do scalar inner loop.
	
	mov $0, %rdx  # j = 0
	movq %rax, %r8  # r8 = i
	
.Linner_loop:
	cmpq %r8, %rdx
	jg .Linner_done
	# Load L[i*n + j]
	movsd (%rbx,%rdx,8), %xmm0
	# Load x[j]
	movsd (%r14,%rdx,8), %xmm1
	# Multiply
	vmulsd %xmm1, %xmm0, %xmm0
	# Accumulate into y[i]
	movsd (%r15,%rax,8), %xmm2
	vaddsd %xmm0, %xmm2, %xmm2
	movsd %xmm2, (%r15,%rax,8)
	# Next j
	incq %rdx
	jmp .Linner_loop
	
.Linner_done:
	# i++
	incq %rax
	jmp .Louter_loop
	
.Ldone:
	add $0x20, %rsp
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret
	
	.size trmv, .-trmv
	.section .note.GNU-stack,"",@progbits
