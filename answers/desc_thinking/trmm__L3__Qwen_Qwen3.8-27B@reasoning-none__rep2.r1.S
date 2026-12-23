	.text
	.globl trmm
	.type trmm, @function

trmm:
	# Arguments (System V):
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
	
	# Save alpha on stack
	movsd %xmm0, -8(%rbp)
	
	# Set up registers:
	# r12 = m
	# r13 = n
	# r14 = A pointer
	# r15 = B pointer
	movq %rdi, %r12      # r12 = m
	movq %rsi, %r13      # r13 = n
	movq %rdx, %r14      # r14 = A
	movq %rcx, %r15      # r15 = B
	
	# Outer loop: for i = 0 to m-1
	# B[i][j] = alpha * sum_{k=i}^{m-1} A[k][i] * B[k][j]
	# Since A is unit lower triangular, A[i][i] = 1, so:
	# B[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
	
	movq $0, %r8         # r8 = i (outer loop index)
	
.Louter_loop:
	cmpq %r12, %r8       # i < m?
	jge .Ldone
    
	# For each i, compute new B[i][j] for all j = 0 to n-1
	# Process j in chunks of 4 using AVX
	
	movq $0, %r10        # r10 = j (inner loop index)
	movq %r13, %r9
	shrq $2, %r9         # r9 = n / 4 (number of full AVX iterations)
	
.Lj_loop_avx:
	# Check if we have at least 4 elements left for AVX
	movq %r10, %rax
	shrq $2, %rax
	cmpq %r9, %rax
	jge .Lj_tail
    
	# j is in r10, i is in r8
	# Compute base pointer for B[i][j]
	# B[i][j] is at B + i*n + j
	movq %r13, %rbx
	imulq %r8, %rbx
	addq %r10, %rbx
	lea 0(%r15, %rbx), %rbx    # rbx = &B[i][j]
	
	# Load B[i][j..j+3] into ymm0 (this is the k=i term since A[i][i]=1)
	vmovupd (%rbx), %ymm0
	
	# Now add contributions from k = i+1 to m-1
	movq %r8, %rax
	addq $1, %rax              # rax = k = i+1
	
.Lk_loop_avx:
	cmpq %r12, %rax            # k < m?
	jge .Lstore_avx
	
	# A[k][i] is at A + k*m + i
	movq %r12, %rcx
	imulq %rax, %rcx
	addq %r8, %rcx
	lea 0(%r14, %rcx), %rcx    # rcx = &A[k][i]
	
	# B[k][j..j+3] is at B + k*n + j
	movq %r13, %rdx
	imulq %rax, %rdx
	addq %r10, %rdx
	lea 0(%r15, %rdx), %rdx    # rdx = &B[k][j..j+3]
	
	# Load B[k][j..j+3]
	vmovupd (%rdx), %ymm1
	
	# Load A[k][i] and broadcast
	vmovsd (%rcx), %xmm2
	vbroadcastsd %xmm2, %ymm2   # ymm2 = broadcast of A[k][i]
	
	# ymm2 = B[k][j..j+3] * A[k][i]
	vmulpd %ymm1, %ymm2, %ymm2
	
	# ymm0 += ymm2
	vaddpd %ymm2, %ymm0, %ymm0
	
	addq $1, %rax              # k++
	jmp .Lk_loop_avx
	
.Lstore_avx:
	# Multiply by alpha and store back
	vmovsd -8(%rbp), %xmm1
	vbroadcastsd %xmm1, %ymm1   # ymm1 = broadcast of alpha
	vmulpd %ymm1, %ymm0, %ymm0  # ymm0 = alpha * ymm0
	
	# Store back to B[i][j..j+3]
	movq %r13, %rbx
	imulq %r8, %rbx
	addq %r10, %rbx
	lea 0(%r15, %rbx), %rbx
	
	vmovupd %ymm0, (%rbx)
	
	addq $4, %r10              # j += 4
	jmp .Lj_loop_avx
	
.Lj_tail:
	# Process remaining j values (0, 1, 2, or 3 left)
	cmpq %r13, %r10            # j < n?
	jge .Lnext_i
	
	# Process one j at a time (scalar)
.Lj_tail_scalar:
	cmpq %r13, %r10            # j < n?
	jge .Lnext_i
	
	# j = r10
	# Compute B[i][j]
	movq %r13, %rbx
	imulq %r8, %rbx
	addq %r10, %rbx
	lea 0(%r15, %rbx), %rbx    # rbx = &B[i][j]
	
	movsd (%rbx), %xmm0        # xmm0 = B[i][j] (k=i term)
	
	# Add contributions from k = i+1 to m-1
	movq %r8, %rax
	addq $1, %rax              # rax = k = i+1
	
.Lk_loop_scalar:
	cmpq %r12, %rax            # k < m?
	jge .Lstore_scalar
	
	# A[k][i]
	movq %r12, %rcx
	imulq %rax, %rcx
	addq %r8, %rcx
	lea 0(%r14, %rcx), %rcx    # rcx = &A[k][i]
	
	movsd (%rcx), %xmm2        # xmm2 = A[k][i]
	
	# B[k][j]
	movq %r13, %rdx
	imulq %rax, %rdx
	addq %r10, %rdx
	lea 0(%r15, %rdx), %rdx    # rdx = &B[k][j]
	
	movsd (%rdx), %xmm1        # xmm1 = B[k][j]
	
	mulpd %xmm1, %xmm2         # xmm2 = B[k][j] * A[k][i]
	addpd %xmm2, %xmm0         # xmm0 += B[k][j] * A[k][i]
	
	addq $1, %rax              # k++
	jmp .Lk_loop_scalar
	
.Lstore_scalar:
	# Multiply by alpha
	mulsd -8(%rbp), %xmm0     # xmm0 = alpha * xmm0
	
	# Store back
	movq %r13, %rbx
	imulq %r8, %rbx
	addq %r10, %rbx
	lea 0(%r15, %rbx), %rbx
	
	movsd %xmm0, (%rbx)
	
	addq $1, %r10              # j++
	jmp .Lj_tail_scalar
	
.Lnext_i:
	addq $1, %r8               # i++
	jmp .Louter_loop
	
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
