	.text
	.globl jacobi2d
	.type jacobi2d, @function
	.p2align 4

jacobi2d:
	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	movq %rsp, %rbp

	movq %rdi, %r15   # tsteps
	movq %rsi, %r14   # n
	movq %rdx, %r12   # A
	movq %rcx, %r13   # B

	# Load 0.2 into xmm0
	# 0.2 in double precision is 0x3FC999999999999A
	subq $16, %rsp
	movabs $0x3FC999999999999A, %rax
	movq %rax, (%rsp)
	movsd (%rsp), %xmm0
	addq $16, %rsp

	# Precompute n*8 for row stride in bytes
	movq %r14, %rax
	shlq $3, %rax
	movq %rax, %rbx   # rbx = n*8 (row stride in bytes)

.Louter:
	cmpq $0, %r15
	jle .Lfinished

	# n-1 for loop bounds
	movq %r14, %rax
	decq %rax             # rax = n - 1

	# i loop
	movq $1, %r12
.Li:
	cmpq %rax, %r12
	jge .Li_end

	# j loop
	movq $1, %r13
.Lj:
	cmpq %rax, %r13
	jge .Lj_end

	# Compute B[i][j] from A
	# offset_bytes = (i*n + j) * 8
	movq %r12, %rax       # rax = i
	imulq %r14, %rax      # rax = i*n
	addq %r13, %rax       # rax = i*n + j
	shlq $3, %rax         # rax = (i*n + j) * 8

	# A_base = A + offset
	movq %r12, %rcx       # rcx = A
	addq %rax, %rcx       # rcx = &A[i][j]

	# Load 5 values from A
	movsd 0(%rcx), %xmm1       # A[i][j]
	movsd -8(%rcx), %xmm2      # A[i][j-1]
	movsd 8(%rcx), %xmm3       # A[i][j+1]

	# A[i+1][j] = *(A[i][j] + n*8)
	movsd 0(%rcx,%rbx), %xmm4     # A[i+1][j]
	# A[i-1][j] = *(A[i][j] - n*8)
	movsd -0(%rcx,%rbx), %xmm5    # A[i-1][j]

	# Sum = A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j]
	addsd %xmm2, %xmm1
	addsd %xmm3, %xmm1
	addsd %xmm4, %xmm1
	addsd %xmm5, %xmm1

	# B[i][j] = 0.2 * sum
	mulsd %xmm0, %xmm1

	# Store to B[i][j]
	# B[i][j] is at the same offset as A[i][j]
	movq %r13, %rcx       # rcx = B
	addq %rax, %rcx       # rcx = &B[i][j]
	movsd %xmm1, 0(%rcx)

	# Now compute A[i][j] from B
	# Same 5-point stencil on B
	# A_new[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
	
	# Recompute &B[i][j]
	movq %r12, %rax       # rax = i
	imulq %r14, %rax      # rax = i*n
	addq %r13, %rax       # rax = i*n + j
	shlq $3, %rax         # rax = (i*n + j) * 8

	movq %r13, %rcx       # rcx = B
	addq %rax, %rcx       # rcx = &B[i][j]

	movsd 0(%rcx), %xmm1       # B[i][j]
	movsd -8(%rcx), %xmm2      # B[i][j-1]
	movsd 8(%rcx), %xmm3       # B[i][j+1]

	# B[i+1][j] = *(B[i][j] + n*8)
	movsd 0(%rcx,%rbx), %xmm4     # B[i+1][j]
	# B[i-1][j] = *(B[i][j] - n*8)
	movsd -0(%rcx,%rbx), %xmm5    # B[i-1][j]

	addsd %xmm2, %xmm1
	addsd %xmm3, %xmm1
	addsd %xmm4, %xmm1
	addsd %xmm5, %xmm1

	mulsd %xmm0, %xmm1

	# Store to A[i][j]
	movq %r12, %rax       # rax = i
	imulq %r14, %rax      # rax = i*n
	addq %r13, %rax       # rax = i*n + j
	shlq $3, %rax         # rax = (i*n + j) * 8

	movq %r12, %rcx       # rcx = A
	addq %rax, %rcx       # rcx = &A[i][j]
	movsd %xmm1, 0(%rcx)

	incq %r13
	jmp .Lj

.Lj_end:
	incq %r12
	jmp .Li

.Li_end:
	decq %r15
	jmp .Louter

.Lfinished:
	xorl %eax, %eax
	leave
	ret

	.size jacobi2d, .-jacobi2d
