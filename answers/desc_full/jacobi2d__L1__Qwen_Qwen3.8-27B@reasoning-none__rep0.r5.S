	.section .text
	.globl jacobi2d
	.type jacobi2d, @function
	.section .note.GNU-stack, "", @progbits

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi=tsteps, rsi=n, rdx=A, rcx=B

jacobi2d:
	cmpq $0, %rdi
	jle .Ldone
	cmpq $3, %rsi
	jl .Ldone

	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r11
	pushq %r10

	movq %rdi, %r12      # r12 = tsteps
	movq %rsi, %r13      # r13 = n
	movq %rdx, %r14      # r14 = A
	movq %rcx, %r15      # r15 = B

	# rbx = n * 8
	movq %r13, %rbx
	shlq $3, %rbx

	# r11 = n - 2
	movq %r13, %r11
	subq $2, %r11

	movsd .Lc02(%rip), %xmm0   # xmm0 = 0.2

.Ltstep:
	# ===== Pass 1: B from A =====
	movq $1, %rax          # i = 1

.Lp1_i:
	# row_off = i * n * 8
	movq %rax, %rcx
	imulq %r13, %rcx       # rcx = i * n
	shlq $3, %rcx          # rcx = i * n * 8

	# A_row = A + row_off
	leaq (%r14,%rcx), %r8  # r8 = &A[i][0]
	# B_row = B + row_off
	leaq (%r15,%rcx), %r9  # r9 = &B[i][0]

	movq $1, %rdx          # j = 1

.Lp1_j:
	# col_off = j * 8
	movq %rdx, %rcx
	shlq $3, %rcx          # rcx = j * 8

	# &A[i][j] = r8 + rcx
	leaq (%r8,%rcx), %r10  # r10 = &A[i][j]

	# Load and sum
	movsd (%r10), %xmm1        # A[i][j]
	movsd -8(%r10), %xmm2      # A[i][j-1]
	addsd %xmm2, %xmm1
	movsd 8(%r10), %xmm2       # A[i][j+1]
	addsd %xmm2, %xmm1

	# A[i+1][j] = &A[i][0] + stride + j*8
	leaq (%r8,%rbx), %r10
	leaq (%r10,%rcx), %r10
	movsd (%r10), %xmm2
	addsd %xmm2, %xmm1

	# A[i-1][j] = &A[i][0] - stride + j*8
	leaq (%r8,%rcx), %r10
	subq %rbx, %r10
	movsd (%r10), %xmm2
	addsd %xmm2, %xmm1

	mulsd %xmm0, %xmm1     # xmm1 = 0.2 * sum

	# Store B[i][j] = r9 + rcx
	leaq (%r9,%rcx), %r10
	movsd %xmm1, (%r10)

	incq %rdx
	cmpq %r11, %rdx
	jle .Lp1_j

	# i++
	incq %rax
	cmpq %r11, %rax
	jle .Lp1_i

	# ===== Pass 2: A from B =====
	movq $1, %rax          # i = 1

.Lp2_i:
	# row_off = i * n * 8
	movq %rax, %rcx
	imulq %r13, %rcx
	shlq $3, %rcx

	# B_row = B + row_off
	leaq (%r15,%rcx), %r8  # r8 = &B[i][0]
	# A_row = A + row_off
	leaq (%r14,%rcx), %r9  # r9 = &A[i][0]

	movq $1, %rdx          # j = 1

.Lp2_j:
	# col_off = j * 8
	movq %rdx, %rcx
	shlq $3, %rcx

	# &B[i][j] = r8 + rcx
	leaq (%r8,%rcx), %r10

	# Load and sum
	movsd (%r10), %xmm1        # B[i][j]
	movsd -8(%r10), %xmm2      # B[i][j-1]
	addsd %xmm2, %xmm1
	movsd 8(%r10), %xmm2       # B[i][j+1]
	addsd %xmm2, %xmm1

	# B[i+1][j] = r8 + stride + rcx
	leaq (%r8,%rbx), %r10
	leaq (%r10,%rcx), %r10
	movsd (%r10), %xmm2
	addsd %xmm2, %xmm1

	# B[i-1][j] = r8 - stride + rcx
	leaq (%r8,%rcx), %r10
	subq %rbx, %r10
	movsd (%r10), %xmm2
	addsd %xmm2, %xmm1

	mulsd %xmm0, %xmm1     # xmm1 = 0.2 * sum

	# Store A[i][j] = r9 + rcx
	leaq (%r9,%rcx), %r10
	movsd %xmm1, (%r10)

	incq %rdx
	cmpq %r11, %rdx
	jle .Lp2_j

	incq %rax
	cmpq %r11, %rax
	jle .Lp2_i

	# tsteps--
	decq %r12
	jne .Ltstep

.Ldone:
	popq %r10
	popq %r11
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.section .rodata
.Lc02:
	.double 0.2
