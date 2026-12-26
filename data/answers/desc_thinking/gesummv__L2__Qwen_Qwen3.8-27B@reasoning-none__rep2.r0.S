	.text
	.globl gesummv
	.type gesummv, @function
gesummv:
	# System V ABI:
	# %rdi = n
	# %rsi = alpha (xmm0)
	# %rdx = beta  (xmm1)
	# %rcx = A
	# %r8  = B
	# %r9  = tmp
	# %r10 = x  (note: 7th arg; but with 6 GP regs, x goes in memory? Let's check)
	# Actually, System V: up to 6 integer args in %rdi,%rsi,%rdx,%rcx,%r8,%r9; floats in XMM.
	# So: 
	# %rdi = n (integer)
	# %rsi = A (pointer)
	# %rdx = B (pointer)
	# %rcx = tmp (pointer)
	# %r8  = x (pointer)
	# %r9  = y (pointer)
	# xmm0 = alpha
	# xmm1 = beta
	
	# Wait, let me re-check the calling convention order for this specific function signature:
	# void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
	# Args:
	# 1. n (long) -> %rdi
	# 2. alpha (double) -> %xmm0
	# 3. beta (double) -> %xmm1
	# 4. A (const double*) -> %rsi
	# 5. B (const double*) -> %rdx
	# 6. tmp (double*) -> %rcx
	# 7. x (const double*) -> %r8
	# 8. y (double*) -> %r9
	
	push %rbp
	mov %rsp, %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	
	# Save arguments to callee-saved or local registers
	mov %rdi, %r12      # n
	mov %xmm0, %xmm2    # alpha -> %xmm2
	mov %xmm1, %xmm3    # beta  -> %xmm3
	mov %rsi, %r13      # A
	mov %rdx, %r14      # B
	mov %rcx, %r15      # tmp
	mov %r8, %rbx       # x
	mov %r9, %r10      # y (r10 is caller-saved, but we're in a function, we can use it if we save/restore or just use another). Let's use r11 or just keep in r10 and be careful. Actually r10 is not callee-saved, but we can use it within this function as long as we don't call anything. But let's save it or use another. Let's use r11 for y? No, r11 is scratch. Let's just keep y in a register we manage. Let's use r10 for y but remember it's volatile. Since we don't call any functions, it's fine. But wait, we need to save rax, rcx, rdx if we use them? No, we already saved what we need.
	
	# Let me re-plan register usage:
	# %r12 = n
	# %r13 = A
	# %r14 = B
	# %r15 = tmp
	# %rbx = x
	# %r10 = y (volatile, but ok within function)
	# %xmm2 = alpha
	# %xmm3 = beta
	# %rcx, %rdx, %rsi, %r8, %r9 are free for computation (caller-saved, we can clobber)
	# %rax is free
	
	# We need to compute:
	# tmp = A * x
	# y = alpha * tmp + beta * (B * x)
	
	# Step 1: Compute tmp = A * x
	# For each i in [0, n):
	#   tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j]
	
	# Step 2: Compute y = alpha * tmp + beta * (B * x)
	# For each i in [0, n):
	#   y[i] = alpha * tmp[i] + beta * (sum_{j=0}^{n-1} B[i*n + j] * x[j])
	
	# Let's use a straightforward double loop without unrolling for simplicity and correctness.
	
	# We'll use a simple scalar approach first, then optimize if needed.
	# Given the constraints, let's write a clear implementation.
	
	# First, compute tmp = A * x
	mov %r12, %rax        # rax = n (outer loop counter i)
	jmp .outer_loop_start
	
	.outer_loop_body:
	# Compute tmp[i] = dot(A[i], x)
	# A[i] starts at A + i*n
	mov %r12, %rcx        # rcx = n (for computing row start)
	mov %rax, %rdx        # rdx = i
	mul %rcx, %rdx        # rdx = i * n
	mov %r13, %rsi        # rsi = A
	add %rdx, %rsi        # rsi = A + i*n (start of row i)
	
	# Now compute dot product of row A[i] with x
	movq $0, %r8          # r8 = inner loop counter j
	movsd %xmm0, %xmm1    # xmm1 = 0.0 (accumulator)
	
	.inner_loop_dot_A:
	cmp %r12, %r8
	jge .end_dot_A
	
	# xmm4 = A[rsi + j*8]
	lea (%rsi, %r8, 8), %rdx
	movsd (%rdx), %xmm4
	
	# xmm5 = x[j]
	lea (%rbx, %r8, 8), %rdx
	movsd (%rdx), %xmm5
	
	mulpd %xmm5, %xmm4
	addpd %xmm4, %xmm1
	
	incl %r8
	jmp .inner_loop_dot_A
	
	.end_dot_A:
	# Store result in tmp[i]
	lea (%r15, %rax, 8), %rdx
	movsd %xmm1, (%rdx)
	
	.outer_loop_start:
	addq $1, %rax
	cmp %r12, %rax
	jl .outer_loop_body
	
	# Now compute y[i] = alpha * tmp[i] + beta * dot(B[i], x)
	# for each i in [0, n)
	mov %r12, %rax        # rax = i (outer loop)
	jmp .outer_y_start
	
	.outer_y_body:
	# Compute dot(B[i], x)
	mov %r12, %rcx
	mov %rax, %rdx
	mul %rcx, %rdx
	mov %r14, %rsi
	add %rdx, %rsi        # rsi = B + i*n
	
	movq $0, %r8
	movsd %xmm0, %xmm1    # accumulator = 0.0
	
	.inner_loop_dot_B:
	cmp %r12, %r8
	jge .end_dot_B
	
	lea (%rsi, %r8, 8), %rdx
	movsd (%rdx), %xmm4
	
	lea (%rbx, %r8, 8), %rdx
	movsd (%rdx), %xmm5
	
	mulpd %xmm5, %xmm4
	addpd %xmm4, %xmm1
	
	incl %r8
	jmp .inner_loop_dot_B
	
	.end_dot_B:
	# Now: y[i] = alpha * tmp[i] + beta * dot_result
	# tmp[i] is at tmp + i*8
	lea (%r15, %rax, 8), %rdx
	movsd (%rdx), %xmm4   # xmm4 = tmp[i]
	
	mulpd %xmm2, %xmm4    # xmm4 = alpha * tmp[i]
	
	mulpd %xmm3, %xmm1    # xmm1 = beta * dot(B[i], x)
	
	addpd %xmm4, %xmm1    # xmm1 = alpha*tmp[i] + beta*dot(B[i],x)
	
	# Store in y[i]
	lea (%r10, %rax, 8), %rdx
	movsd %xmm1, (%rdx)
	
	.outer_y_start:
	addq $1, %rax
	cmp %r12, %rax
	jl .outer_y_body
	
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret

	.size gesummv, .-gesummv
