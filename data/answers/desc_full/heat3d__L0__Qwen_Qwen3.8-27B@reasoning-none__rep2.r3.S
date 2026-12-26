	.text
	.globl heat3d
	.type heat3d, @function

heat3d:
	# Arguments (System V):
	#   %rdi = tsteps
	#   %rsi = n
	#   %rdx = A
	#   %rcx = B

	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r8
	pushq %r9
	pushq %r10
	pushq %r11

	# Save arguments
	movq %rdi, %r14    # tsteps
	movq %rsi, %r15    # n
	movq %rdx, %r12    # A pointer
	movq %rcx, %r13    # B pointer

	# Precompute
	movq %r15, %rax
	decq %rax
	movq %rax, %r11    # n - 1

	movq %r15, %rax
	imulq %r15, %rax
	movq %rax, %r10    # n * n

	# Store constant 0.125 on stack
	# 0.125 = 0x3F80000000000000
	movabs $0x3F80000000000000, %rax
	movq %rax, -8(%rbp)

	# Time loop
.Ltime_loop:
	cmpq $0, %r14
	jle .Ldone

	# === First pass: B from A ===
	movq $1, %rax
.Louter_i_1:
	cmpq %r11, %rax
	jge .Lsecond_half

	movq $1, %rcx
.Lmid_j_1:
	cmpq %r11, %rcx
	jge .Lnext_i_1

	# base = (i * n + j) * n
	movq %rax, %r8
	imulq %r15, %r8
	addq %rcx, %r8
	imulq %r15, %r8    # r8 = (i*n + j)*n

	movq $1, %rdx
.Linner_k_1:
	cmpq %r11, %rdx
	jge .Lnext_j_1

	# center index = r8 + rdx
	movq %r8, %r9
	addq %rdx, %r9      # r9 = (i*n + j)*n + k

	# Load A[i,j,k]
	movsd (%r12, %r9, 8), %xmm0

	# Load A[i-1,j,k]: index = r9 - n*n
	movq %r9, %rax
	subq %r10, %rax
	movsd (%r12, %rax, 8), %xmm1

	# Load A[i+1,j,k]: index = r9 + n*n
	movq %r9, %rax
	addq %r10, %rax
	movsd (%r12, %rax, 8), %xmm2

	# Load A[i,j-1,k]: index = r9 - n
	movq %r9, %rax
	subq %r15, %rax
	movsd (%r12, %rax, 8), %xmm3

	# Load A[i,j+1,k]: index = r9 + n
	movq %r9, %rax
	addq %r15, %rax
	movsd (%r12, %rax, 8), %xmm4

	# Load A[i,j,k-1]: index = r9 - 1
	movq %r9, %rax
	decq %rax
	movsd (%r12, %rax, 8), %xmm5

	# Load A[i,j,k+1]: index = r9 + 1
	movq %r9, %rax
	incq %rax
	movsd (%r12, %rax, 8), %xmm6

	# 2*A[i,j,k]
	movsd %xmm0, %xmm7
	addsd %xmm0, %xmm7

	# term_i = A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
	movsd %xmm2, %xmm10
	subsd %xmm7, %xmm10
	addsd %xmm1, %xmm10

	# term_j = A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]
	movsd %xmm4, %xmm11
	subsd %xmm7, %xmm11
	addsd %xmm3, %xmm11

	# term_k = A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]
	movsd %xmm6, %xmm9
	subsd %xmm7, %xmm9
	addsd %xmm5, %xmm9

	# sum = term_i + term_j + term_k
	addsd %xmm11, %xmm10
	addsd %xmm9, %xmm10

	# result = 0.125 * sum + A[i,j,k]
	movsd -8(%rbp), %xmm7
	mulsd %xmm10, %xmm7
	addsd %xmm0, %xmm7

	# Store to B[i,j,k]
	movsd %xmm7, (%r13, %r9, 8)

	addq $1, %rdx
	jmp .Linner_k_1

.Lnext_j_1:
	addq $1, %rcx
	jmp .Lmid_j_1

.Lnext_i_1:
	addq $1, %rax
	jmp .Louter_i_1

.Lsecond_half:
	# === Second pass: A from B ===
	movq $1, %rax
.Louter_i_2:
	cmpq %r11, %rax
	jge .Lend_time

	movq $1, %rcx
.Lmid_j_2:
	cmpq %r11, %rcx
	jge .Lnext_i_2

	movq %rax, %r8
	imulq %r15, %r8
	addq %rcx, %r8
	imulq %r15, %r8    # r8 = (i*n + j)*n

	movq $1, %rdx
.Linner_k_2:
	cmpq %r11, %rdx
	jge .Lnext_j_2

	# center index = r8 + rdx
	movq %r8, %r9
	addq %rdx, %r9      # r9 = (i*n + j)*n + k

	# Load B[i,j,k]
	movsd (%r13, %r9, 8), %xmm0

	# Load B[i-1,j,k]: index = r9 - n*n
	movq %r9, %rax
	subq %r10, %rax
	movsd (%r13, %rax, 8), %xmm1

	# Load B[i+1,j,k]: index = r9 + n*n
	movq %r9, %rax
	addq %r10, %rax
	movsd (%r13, %rax, 8), %xmm2

	# Load B[i,j-1,k]: index = r9 - n
	movq %r9, %rax
	subq %r15, %rax
	movsd (%r13, %rax, 8), %xmm3

	# Load B[i,j+1,k]: index = r9 + n
	movq %r9, %rax
	addq %r15, %rax
	movsd (%r13, %rax, 8), %xmm4

	# Load B[i,j,k-1]: index = r9 - 1
	movq %r9, %rax
	decq %rax
	movsd (%r13, %rax, 8), %xmm5

	# Load B[i,j,k+1]: index = r9 + 1
	movq %r9, %rax
	incq %rax
	movsd (%r13, %rax, 8), %xmm6

	# 2*B[i,j,k]
	movsd %xmm0, %xmm7
	addsd %xmm0, %xmm7

	# term_i = B[i+1,j,k] - 2*B[i,j,k] + B[i-1,j,k]
	movsd %xmm2, %xmm10
	subsd %xmm7, %xmm10
	addsd %xmm1, %xmm10

	# term_j = B[i,j+1,k] - 2*B[i,j,k] + B[i,j-1,k]
	movsd %xmm4, %xmm11
	subsd %xmm7, %xmm11
	addsd %xmm3, %xmm11

	# term_k = B[i,j,k+1] - 2*B[i,j,k] + B[i,j,k-1]
	movsd %xmm6, %xmm9
	subsd %xmm7, %xmm9
	addsd %xmm5, %xmm9

	# sum = term_i + term_j + term_k
	addsd %xmm11, %xmm10
	addsd %xmm9, %xmm10

	# result = 0.125 * sum + B[i,j,k]
	movsd -8(%rbp), %xmm7
	mulsd %xmm10, %xmm7
	addsd %xmm0, %xmm7

	# Store to A[i,j,k]
	movsd %xmm7, (%r12, %r9, 8)

	addq $1, %rdx
	jmp .Linner_k_2

.Lnext_j_2:
	addq $1, %rcx
	jmp .Lmid_j_2

.Lnext_i_2:
	addq $1, %rax
	jmp .Louter_i_2

.Lend_time:
	decq %r14
	jmp .Ltime_loop

.Ldone:
	popq %r11
	popq %r10
	popq %r9
	popq %r8
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size heat3d, .-heat3d
