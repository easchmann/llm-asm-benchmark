	.text
	.globl gemm
	.type gemm, @function

gemm:
	# System V calling convention:
	# rdi = ni
	# rsi = nj
	# rdx = nk
	# xmm0 = alpha
	# xmm1 = beta
	# rcx = C
	# r8  = A
	# r9  = B

	# Save callee-saved registers
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %rbx
	pushq %r10
	pushq %r11
	movq %rsp, %rbp

	# Load arguments into dedicated registers
	movq %rdi, %r12      # ni
	movq %rsi, %r13      # nj
	movq %rdx, %r14      # nk
	movq %rcx, %rbx      # C
	movq %r8, %r10       # A
	movq %r9, %r11       # B

	# Save alpha and beta on stack (since we clobber xmm registers)
	movupd %xmm0, 8(%rbp)   # save alpha
	movupd %xmm1, 16(%rbp)  # save beta

	# Check if any dimension is <= 0
	cmpq $0, %r12
	jle .done
	cmpq $0, %r13
	jle .done
	cmpq $0, %r14
	jle .done

	# i loop
	movq $0, %rax    # i
.i_loop:
	cmpq %r12, %rax
	jge .done_i

	# Precompute base pointers for row i
	# A_row = A + i * nk * 8
	# C_row = C + i * nj * 8
	movq %rax, %rcx
	imulq %r14, %rcx       # rcx = i * nk
	sall $3, %rcx          # rcx = i * nk * 8
	addq %r10, %rcx        # rcx = A_row

	movq %rax, %r8
	imulq %r13, %r8        # r8 = i * nj
	sall $3, %r8           # r8 = i * nj * 8
	addq %rbx, %r8         # r8 = C_row

	# j loop for beta * C[i][j]
	movq $0, %rdx    # j
.j_loop_beta:
	cmpq %r13, %rdx
	jge .done_j_beta

	# C_row + j*8
	movq %rdx, %rax
	sall $3, %rax
	leaq (%r8,%rax), %rax   # rax = &C[i][j]

	# Load C[i][j]
	movsd (%rax), %xmm2

	# Multiply by beta
	movupd 16(%rbp), %xmm3
	mulsd %xmm3, %xmm2

	# Store back
	movsd %xmm2, (%rax)

	incl %rdx
	jmp .j_loop_beta

.done_j_beta:

	# k loop
	movq $0, %rdx      # k
.k_loop:
	cmpq %r14, %rdx
	jge .done_k

	# For this k:
	# A[i][k] is at A_row + k*8
	# Load it
	movq %rdx, %rax
	sall $3, %rax
	leaq (%rcx,%rax), %rax   # rax = &A[i][k]

	movsd (%rax), %xmm4

	# Multiply by alpha
	movupd 8(%rbp), %xmm5
	mulsd %xmm5, %xmm4
	# xmm4 = alpha * A[i][k]

	# B_row = B + k * nj * 8
	movq %rdx, %rax
	imulq %r13, %rax
	sall $3, %rax
	addq %r11, %rax          # rax = B_row

	# j loop for accumulation
	movq $0, %rcx    # j
.j_loop_acc:
	cmpq %r13, %rcx
	jge .done_j_acc

	# B_row + j*8
	movq %rcx, %rax
	sall $3, %rax
	leaq (%rax), %rax   # actually need to add to B_row
	# Wait, I lost B_row. Let me restructure.

	# Let me restructure the k loop to keep B_row in a register
.done_j_acc:
	# This won't work. Let me redo the k loop properly.

	# Actually, let me restart the inner loop with proper register usage
	movq $0, %rcx    # j
.j_loop_acc2:
	cmpq %r13, %rcx
	jge .done_j_acc2

	# B[k][j] = B_row + j*8
	# We need B_row. Let's compute it each time or store it.
	# Better to compute B_row once per k.

	# Let me redo the k loop from scratch with better register management
	# I'll use a different approach: store B_row pointer in a register

	movq %rdx, %rax
	imulq %r13, %rax
	sall $3, %rax
	addq %r11, %rax          # rax = B_row (k * nj * 8 + B)
	movq %rax, %r15          # save B_row in r15

	movq $0, %rcx    # j
.j_loop_acc3:
	cmpq %r13, %rcx
	jge .done_j_acc3

	# B[k][j] = B_row + j*8
	movq %rcx, %rax
	sall $3, %rax
	leaq (%r15,%rax), %rax   # rax = &B[k][j]

	movsd (%rax), %xmm6

	# Multiply by (alpha * A[i][k])
	mulsd %xmm4, %xmm6

	# C[i][j] = C_row + j*8
	# C_row is at r8 (from earlier)
	movq %rcx, %rax
	sall $3, %rax
	leaq (%r8,%rax), %rax    # rax = &C[i][j]

	# Load C[i][j], add, store
	movsd (%rax), %xmm7
	addsd %xmm6, %xmm7
	movsd %xmm7, (%rax)

	incl %rcx
	jmp .j_loop_acc3

.done_j_acc3:

	incl %rdx
	jmp .k_loop

.done_k:

	incl %rax
	jmp .i_loop

.done_i:

.done:
	# Restore callee-saved registers
	movq %rbp, %rsp
	popq %r11
	popq %r10
	popq %rbx
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	ret

	.size gemm, .-gemm
