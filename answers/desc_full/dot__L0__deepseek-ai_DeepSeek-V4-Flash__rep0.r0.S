	.text
	.globl dot
	.type dot, @function
dot:
	# rdi = n, rsi = x, rdx = y
	# n >= 1
	
	# xmm0 will accumulate the dot product
	xorpd %xmm0, %xmm0
	
	# Use AVX (ymm registers) if n >= 4, otherwise fallback to scalar/SSE.
	# We'll process 4 doubles at a time with AVX.
	
	# Calculate number of 4-element blocks
	movq %rdi, %rcx
	shrq $2, %rcx            # rcx = n / 4
	
	# If no blocks (n < 4), jump to scalar loop
	testq %rcx, %rcx
	jz .Lscalar
	
	# Prepare mask for last partial block (n % 4)
	movq %rdi, %r8
	andq $3, %r8             # r8 = n % 4
	
	# Vectorized loop over full 4-element blocks
	xorl %eax, %eax          # i = 0
.Lvector_loop:
	# Load 4 doubles from x and y
	vmovupd (%rsi,%rax,8), %ymm1
	vmovupd (%rdx,%rax,8), %ymm2
	vmulpd %ymm2, %ymm1, %ymm1
	vaddpd %ymm1, %ymm0, %ymm0
	addq $4, %rax
	decq %rcx
	jnz .Lvector_loop
	
	# Reduce ymm0 to xmm0 (sum of 4 lanes)
	vextractf128 $1, %ymm0, %xmm1
	vaddpd %xmm1, %xmm0, %xmm0
	# Now xmm0 has sum of 4 doubles, but we need scalar sum
	# Horizontal add: sum low and high halves
	vhaddpd %xmm0, %xmm0, %xmm0
	# Now xmm0[0] = sum, but we need double result. We'll store to return.
	# Actually we can just keep in xmm0 (lower 64 bits contain sum)
	# But we have not processed remainder.
	
	# Check remainder
	testq %r8, %r8
	jz .Ldone
	
	# Scalar process remainder
	# r8 = remainder count, rax = index of processed elements (multiple of 4)
	# Use rax as index, process r8 elements
.Lscalar_rem:
	movq %r8, %rcx          # count
	xorl %r9d, %r9d         # j = 0
.Lscalar_rem_loop:
	vmovsd (%rsi,%rax,8), %xmm1
	vmulsd (%rdx,%rax,8), %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0
	incq %rax
	incq %r9
	cmpq %rcx, %r9
	jb .Lscalar_rem_loop
	jmp .Ldone
	
.Lscalar:
	# n < 4: scalar loop over all elements
	xorl %eax, %eax          # i = 0
.Lscalar_loop:
	vmovsd (%rsi,%rax,8), %xmm1
	vmulsd (%rdx,%rax,8), %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0
	incq %rax
	cmpq %rdi, %rax
	jb .Lscalar_loop
	
.Ldone:
	# Result is in xmm0 (lower 64 bits)
	ret
	.size dot, .-dot
