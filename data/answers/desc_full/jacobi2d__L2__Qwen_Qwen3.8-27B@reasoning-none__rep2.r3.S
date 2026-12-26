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
	subq $8, %rsp
	movabs $0x3FC999999999999A, %rax
	movq %rax, (%rsp)
	movsd (%rsp), %xmm0
	addq $8, %rsp

	# Precompute n*8 for row stride in bytes
	movq %r14, %rax
	shlq $3, %rax
	movq %rax, %rbx   # rbx = n*8 (row stride in bytes)

.Louter:
	cmpq $0, %r15
	jle .Lfinished

	# n-2 is the last index to iterate (i goes from 1 to n-2 inclusive)
	movq %r14, %rax
	subq $2, %rax     # rax = n - 2

	# i loop
	movq $1, %r12
.Li:
	cmpq %rax, %r12
	jg .Li_end

	# j loop
	movq $1, %r13
.Lj:
	cmpq %rax, %r13
	jg .Lj_end

	# Compute offset for element (i, j)
	movq %r12, %rax       # rax = i
	imulq %r14, %rax      # rax = i*n
	addq %r13, %rax       # rax = i*n + j
	shlq $3, %rax         # rax = (i*n + j) * 8

	# Pointers
	movq %r12, %rcx       # A base
	addq %rax, %rcx       # rcx = &A[i][j]
	movq %r13, %r8        # B base
	addq %rax, %r8        # r8 = &B[i][j]

	# Load 5 values from A
	movsd 0(%rcx), %xmm1       # A[i][j]
	movsd -8(%rcx), %xmm2      # A[i][j-1]
	movsd 8(%rcx), %xmm3       # A[i][j+1]
	movsd 0(%rcx,%rbx), %xmm4  # A[i+1][j]
	movsd -0(%rcx,%rbx), %xmm5 # A[i-1][j]

	# Sum
	addsd %xmm2, %xmm1
	addsd %xmm3, %xmm1
	addsd %xmm4, %xmm1
	addsd %xmm5, %xmm1

	# B[i][j] = 0.2 * sum
	mulsd %xmm0, %xmm1
	movsd %xmm1, 0(%r8)

	# Now compute A[i][j] from B
	# Load 5 values from B
	movsd 0(%r8), %xmm1        # B[i][j]
	movsd -8(%r8), %xmm2       # B[i][j-1]
	movsd 8(%r8), %xmm3        # B[i][j+1]
	movsd 0(%r8,%rbx), %xmm4   # B[i+1][j]
	movsd -0(%r8,%rbx), %xmm5  # B[i-1][j]

	# Sum
	addsd %xmm2, %xmm1
	addsd %xmm3, %xmm1
	addsd %xmm4, %xmm1
	addsd %xmm5, %xmm1

	# A[i][j] = 0.2 * sum
	mulsd %xmm0, %xmm1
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
