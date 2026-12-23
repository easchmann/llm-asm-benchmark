	.text
	.globl gesummv
	.type gesummv, @function
gesummv:
	push %rbp
	mov %rsp, %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	push %r10

	# System V calling convention for:
	# void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
	# Integer args: %rdi=n, %rsi=A, %rdx=B, %rcx=tmp, %r8=x, %r9=y
	# Float args: %xmm0=alpha, %xmm1=beta

	mov %rdi, %r12      # r12 = n
	mov %rsi, %r13      # r13 = A
	mov %rdx, %r14      # r14 = B
	mov %rcx, %r15      # r15 = tmp
	mov %r8, %rbx       # rbx = x
	mov %r9, %r10       # r10 = y
	movsd %xmm0, %xmm2  # xmm2 = alpha
	movsd %xmm1, %xmm3  # xmm3 = beta

	# Step 1: Compute tmp = A * x
	# For each i in [0, n):
	#   tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j]

	movq $0, %rax        # rax = i (outer loop counter)
	jmp .outer_A_start

	.outer_A_body:
	# Compute tmp[i] = dot(A[i], x)
	# A[i] starts at A + i*n

	mov %r12, %rcx        # rcx = n
	mov %rax, %rdx        # rdx = i
	imul %rcx, %rdx       # rdx = i * n
	lea (%r13, %rdx, 8), %rsi  # rsi = A + i*n*8 (start of row i in bytes)

	movq $0, %r8          # r8 = j (inner loop counter)
	pxor %xmm1, %xmm1     # xmm1 = 0.0 (accumulator)

	.inner_dot_A:
	cmp %r12, %r8
	jge .end_dot_A

	# xmm4 = A[i*n + j]
	movsd (%rsi, %r8, 8), %xmm4

	# xmm5 = x[j]
	movsd (%rbx, %r8, 8), %xmm5

	mulpd %xmm5, %xmm4
	addpd %xmm4, %xmm1

	incl %r8
	jmp .inner_dot_A

	.end_dot_A:
	# Store result in tmp[i]
	movsd %xmm1, (%r15, %rax, 8)

	.outer_A_start:
	addq $1, %rax
	cmp %r12, %rax
	jl .outer_A_body

	# Step 2: Compute y = alpha * tmp + beta * (B * x)
	# For each i in [0, n):
	#   y[i] = alpha * tmp[i] + beta * (sum_{j=0}^{n-1} B[i*n + j] * x[j])

	movq $0, %rax        # rax = i (outer loop)
	jmp .outer_B_start

	.outer_B_body:
	# Compute dot(B[i], x)
	mov %r12, %rcx
	mov %rax, %rdx
	imul %rcx, %rdx       # rdx = i * n
	lea (%r14, %rdx, 8), %rsi  # rsi = B + i*n*8

	movq $0, %r8
	pxor %xmm1, %xmm1     # accumulator = 0.0

	.inner_dot_B:
	cmp %r12, %r8
	jge .end_dot_B

	# xmm4 = B[i*n + j]
	movsd (%rsi, %r8, 8), %xmm4

	# xmm5 = x[j]
	movsd (%rbx, %r8, 8), %xmm5

	mulpd %xmm5, %xmm4
	addpd %xmm4, %xmm1

	incl %r8
	jmp .inner_dot_B

	.end_dot_B:
	# Now: y[i] = alpha * tmp[i] + beta * dot(B[i], x)
	# tmp[i] is at tmp + i*8
	movsd (%r15, %rax, 8), %xmm4   # xmm4 = tmp[i]

	mulpd %xmm2, %xmm4    # xmm4 = alpha * tmp[i]

	mulpd %xmm3, %xmm1    # xmm1 = beta * dot(B[i], x)

	addpd %xmm4, %xmm1    # xmm1 = alpha*tmp[i] + beta*dot(B[i],x)

	# Store in y[i]
	movsd %xmm1, (%r10, %rax, 8)

	.outer_B_start:
	addq $1, %rax
	cmp %r12, %rax
	jl .outer_B_body

	pop %r10
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret

	.size gesummv, .-gesummv
