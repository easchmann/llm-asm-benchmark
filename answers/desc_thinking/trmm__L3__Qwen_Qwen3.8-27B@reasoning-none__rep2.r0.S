	.text
	.globl trmm
	.type trmm, @function

trmm:
	# Arguments:
	#   rdi = m
	#   rsi = n
	#   xmm0 = alpha (double)
	#   rdx = A (const double*)
	#   rcx = B (double*)
	
	# Save callee-saved registers
	push %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	mov %rsp, %rbp
	
	# rdi = m
	# rsi = n
	# xmm0 = alpha
	# rdx = A
	# rcx = B
	
	# Set up:
	# m is in rdi
	# n is in rsi
	# alpha in xmm0
	# A pointer in rdx
	# B pointer in rcx
	
	movq %rdi, %r12      # r12 = m
	movq %rsi, %r13      # r13 = n
	movq %rdx, %r14      # r14 = A
	movq %rcx, %r15      # r15 = B
	# alpha is in xmm0, save it
	movsd %xmm0, -8(%rbp)  # save alpha on stack
	movsd -8(%rbp), %xmm1  # alpha in xmm1
	
	# Outer loop: for i = 0 to m-1
	# B[i][j] = alpha * sum_{k=i}^{m-1} A[k][i] * B[k][j]
	# 
	# A is unit lower triangular: A[i][i] = 1, A[k][i] for k > i are used, A[k][i] for k < i are 0
	# So sum starts from k=i where A[i][i]=1, then k=i+1 to m-1
	
	movq $0, %r12        # r12 = i (row index of B and column of A)
	
.Louter_loop:
	cmpq %r13, %r12      # i < m? Wait, r13 = n, but we need i < m
	# Actually r13 = n, but outer loop goes over i from 0 to m-1
	# Let me re-read: r12 was m originally, but I overwrote it. Let me re-check.
	# I set r12 = m, then at the start of the loop I do movq $0, %r12 which is wrong.
	# Let me fix: use r12 as i, and keep m in another register.
	
	# Let me redo the register allocation:
	# r14 = A, r15 = B, r13 = n
	# I need m. Let me reload from the stack or use a different approach.
	
	# Actually, I overwrote r12 with 0. Let me use a different register for i.
	# Let me use: r12 = m (saved), r13 = n, r14 = A, r15 = B
	# Use r8, r9, r10, r11, or others for loop variables.
	
	# Let me restart the register usage more carefully:
	# After the initial setup:
	# r12 = m
	# r13 = n  
	# r14 = A
	# r15 = B
	# xmm1 = alpha
	
	# Outer loop variable i: use r8
	# Inner loop variable k: use r9
	# j loop: use r10 or vectorize over j
	
	movq $0, %r8         # r8 = i = 0
	
.Louter_loop2:
	cmpq %r12, %r8       # i < m?
	jge .Ldone
    
	# For each i, compute B[i][j] for all j
	# B[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
	# Note: A[i][i] = 1, so the k=i term is just B[i][j]
	
	# We need to process j = 0 to n-1
	# Vectorize over j using AVX (256-bit = 4 doubles) or SSE (128-bit = 2 doubles)
	# Let's use AVX with 4 doubles per iteration
	
	# First, handle the base: acc = B[i][j] (since A[i][i]=1)
	# Then add contributions from k = i+1 to m-1: acc += A[k][i] * B[k][j]
	# Finally multiply by alpha and store
	
	# Let's process j in chunks of 4 using AVX
	movq $0, %r10        # r10 = j = 0
	movq %r13, %r11      # r11 = n (for bounds)
	
	# Compute how many j's we can process with full AVX (4 at a time)
	movq %r13, %r9
	shrq $2, %r9         # r9 = n / 4
	# r13 % 4 = remainder
	
.Lj_loop_avx:
	# j < (n - (n%4))? i.e., process full groups of 4
	# Actually, let me just loop j from 0 to n-1 step 4, handling the tail separately.
	
	movq %r10, %rax      # save j
	shrq $2, %rax        # group index
	cmpq %r9, %rax
	jge .Lj_tail
    
	# Process 4 j values at a time
	# acc[j..j+3] = B[i][j..j+3]
	movq %r15, %rax      # rax = B
	movq %r8, %rcx       # rcx = i
	movq %r10, %r11      # r11 = j
	# B[i][j] is at B + i*n + j
	# Since n might not be a multiple of anything, we need to compute the offset
	movq %r13, %rbx      # rbx = n
	imulq %rcx, %rbx     # rbx = i * n
	addq %r11, %rbx      # rbx = i*n + j
	lea 0(%r15, %rbx), %rbx   # rbx = &B[i][j]
	
	vmovupm256 (%rbx), %ymm0  # ymm0 = B[i][j..j+3]
	
	# Now add contributions from k = i+1 to m-1
	movq %r8, %rax       # rax = i (current row)
	addq $1, %rax        # rax = i+1 = k start
	
.Lk_loop_avx:
	cmpq %r12, %rax      # k < m?
	jge .Lstore_avx
	
	# k is in rax, i is in r8
	# A[k][i] is at A + k*m + i
	# Since A is m x m row-major
	movq %r12, %rcx      # rcx = m
	imulq %rax, %rcx     # rcx = k * m
	addq %r8, %rcx       # rcx = k*m + i
	lea 0(%r14, %rcx), %rcx   # rcx = &A[k][i]
	
	# A[k][i] is a scalar (double)
	vmovsd (%rcx), %xmm2
	
	# B[k][j..j+3] is at B + k*n + j
	movq %r13, %rdx      # rdx = n
	imulq %rax, %rdx     # rdx = k * n
	addq %r11, %rdx      # rdx = k*n + j
	lea 0(%r15, %rdx), %rdx   # rdx = &B[k][j..j+3]
	
	vmovupm256 (%rdx), %ymm1  # ymm1 = B[k][j..j+3]
	
	# We need to multiply ymm1 by the scalar A[k][i] and add to ymm0
	# Broadcast A[k][i] to all 4 lanes
	vbroadcasterm256 (%rcx), %ymm2   # ymm2 = broadcast of A[k][i]
	
	vmulpd %ymm1, %ymm2, %ymm2     # ymm2 = B[k][j..j+3] * A[k][i]
	vaddpd %ymm2, %ymm0, %ymm0     # ymm0 += B[k][j..j+3] * A[k][i]
	
	addq $1, %rax        # k++
	jmp .Lk_loop_avx
	
.Lstore_avx:
	# Multiply by alpha and store back to B[i][j..j+3]
	vmulsd %xmm1, %xmm0, %xmm0  # Wait, ymm0 is 256-bit, alpha is scalar in xmm1
	# Need to multiply the whole ymm0 by alpha
	vbroadcasterm256 -8(%rbp), %ymm1   # ymm1 = broadcast of alpha
	vmulpd %ymm1, %ymm0, %ymm0         # ymm0 = alpha * ymm0
	
	# Store back to B[i][j..j+3]
	movq %r13, %rbx      # rbx = n
	imulq %r8, %rbx      # rbx = i * n
	addq %r11, %rbx      # rbx = i*n + j
	lea 0(%r15, %rbx), %rbx   # rbx = &B[i][j..j+3]
	
	vmovupm256 %ymm0, (%rbx)
	
	addq $4, %r10        # j += 4
	jmp .Lj_loop_avx
	
.Lj_tail:
	# Process remaining j values (0, 1, 2, or 3 left)
	movq %r10, %r11      # r11 = current j
	cmpq %r13, %r11      # j < n?
	jge .Lnext_i
	
	# Process one j at a time (scalar)
.Lj_tail_scalar:
	cmpq %r13, %r11      # j < n?
	jge .Lnext_i
	
	# j = r11
	# acc = B[i][j]
	movq %r13, %rbx      # rbx = n
	imulq %r8, %rbx      # rbx = i * n
	addq %r11, %rbx      # rbx = i*n + j
	lea 0(%r15, %rbx), %rbx   # rbx = &B[i][j]
	
	movsd (%rbx), %xmm0  # xmm0 = B[i][j]
	
	# Add contributions from k = i+1 to m-1
	movq %r8, %rax       # rax = i
	addq $1, %rax        # rax = i+1 = k
	
.Lk_loop_scalar:
	cmpq %r12, %rax      # k < m?
	jge .Lstore_scalar
	
	# A[k][i]
	movq %r12, %rcx      # rcx = m
	imulq %rax, %rcx     # rcx = k * m
	addq %r8, %rcx       # rcx = k*m + i
	lea 0(%r14, %rcx), %rcx   # rcx = &A[k][i]
	
	movsd (%rcx), %xmm2  # xmm2 = A[k][i]
	
	# B[k][j]
	movq %r13, %rdx      # rdx = n
	imulq %rax, %rdx     # rdx = k * n
	addq %r11, %rdx      # rdx = k*n + j
	lea 0(%r15, %rdx), %rdx   # rdx = &B[k][j]
	
	movsd (%rdx), %xmm1  # xmm1 = B[k][j]
	
	mulpd %xmm1, %xmm2   # xmm2 = B[k][j] * A[k][i]
	addpd %xmm2, %xmm0   # xmm0 += B[k][j] * A[k][i]
	
	addq $1, %rax        # k++
	jmp .Lk_loop_scalar
	
.Lstore_scalar:
	# Multiply by alpha
	mulsd -8(%rbp), %xmm0  # xmm0 = alpha * xmm0
	
	# Store back
	movq %r13, %rbx      # rbx = n
	imulq %r8, %rbx      # rbx = i * n
	addq %r11, %rbx      # rbx = i*n + j
	lea 0(%r15, %rbx), %rbx   # rbx = &B[i][j]
	
	movsd %xmm0, (%rbx)
	
	addq $1, %r11        # j++
	jmp .Lj_tail_scalar
	
.Lnext_i:
	addq $1, %r8         # i++
	jmp .Louter_loop2
	
.Ldone:
	# Restore registers and return
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret

	.size trmm, .-trmm
