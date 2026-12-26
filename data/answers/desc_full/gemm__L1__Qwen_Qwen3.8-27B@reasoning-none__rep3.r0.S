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

	# Keep alpha in xmm0, beta in xmm1
	# But we need to save them since we might use xmm0/xmm1 in inner loops
	# Actually, let's keep them in registers we won't clobber easily.
	# Let's use xmm0 for alpha and xmm1 for beta, but be careful.

	# Actually, let's store alpha and beta in memory or keep in xmm registers
	# that we don't clobber. We'll use xmm0 for alpha, xmm1 for beta,
	# and be careful in the inner loop.

	# But in the inner loop we need to multiply A[i][k] * B[k][j] and accumulate.
	# We'll use xmm2 for the accumulator for a given (i,j) across k.

	# Main loop structure:
	# for i in 0..ni-1:
	#   for j in 0..nj-1:
	#     C[i,j] = beta * C[i,j]
	#   for k in 0..nk-1:
	#     for j in 0..nj-1:
	#       C[i,j] += alpha * A[i,k] * B[k,j]

	# Let's implement this.

	# Check if ni == 0 or nj == 0 or nk == 0 (though problem says at least 1)
	cmpq $0, %r12
	jle .done
	cmpq $0, %r13
	jle .done
	cmpq $0, %r14
	jle .done

	# We need to save alpha and beta. Let's put them in xmm0 and xmm1,
	# but we'll need them in the inner loop. Let's keep them there and
	# use other xmm registers for computation.

	# Load alpha into xmm0, beta into xmm1
	# They are already in xmm0 and xmm1 from the call convention.

	movupd %xmm0, 8(%rbp)   # save alpha
	movupd %xmm1, 16(%rbp)  # save beta

	# i loop
	movq $0, %rax    # i
.i_loop:
	cmpq %rax, %r12
	jge .done_i

	# j loop for beta * C[i][j]
	movq $0, %rcx    # j
.j_loop_beta:
	cmpq %rcx, %r13
	jge .done_j_beta

	# C index = i * nj + j
	# A[i] = A + i * nk * 8
	# Let's compute pointers

	# C[i][j] offset = i * nj + j
	movq %rax, %r8
	imulq %r13, %r8       # r8 = i * nj
	addq %rcx, %r8        # r8 = i * nj + j
	sall $3, %r8          # r8 = (i * nj + j) * 8
	addq %rbx, %r8        # r8 = &C[i][j]

	# Load C[i][j]
	movsd (%r8), %xmm2

	# Multiply by beta
	movupd 16(%rbp), %xmm3
	mulsd %xmm3, %xmm2

	# Store back
	movsd %xmm2, (%r8)

	incl %rcx
	jmp .j_loop_beta

.done_j_beta:

	# k loop
	movq $0, %rdx      # k
.k_loop:
	cmpq %rdx, %r14
	jge .done_k

	# For this k, we need to iterate j from 0 to nj-1
	# and do C[i][j] += alpha * A[i][k] * B[k][j]

	# A[i][k] = A + i * nk + k
	# B[k][j] = B + k * nj + j

	# Compute A[i][k] address
	movq %rax, %r8
	imulq %r14, %r8       # r8 = i * nk
	addq %rdx, %r8        # r8 = i * nk + k
	sall $3, %r8          # r8 = (i * nk + k) * 8
	addq %r10, %r8        # r8 = &A[i][k]

	# Load A[i][k]
	movsd (%r8), %xmm4

	# Multiply by alpha
	movupd 8(%rbp), %xmm5
	mulsd %xmm5, %xmm4

	# Now xmm4 = alpha * A[i][k]

	# j loop for accumulation
	movq $0, %rcx    # j
.j_loop_acc:
	cmpq %rcx, %r13
	jge .done_j_acc

	# B[k][j] address
	movq %rdx, %r8
	imulq %r13, %r8       # r8 = k * nj
	addq %rcx, %r8        # r8 = k * nj + j
	sall $3, %r8          # r8 = (k * nj + j) * 8
	addq %r11, %r8        # r8 = &B[k][j]

	# Load B[k][j]
	movsd (%r8), %xmm6

	# Multiply by (alpha * A[i][k])
	mulsd %xmm4, %xmm6

	# C[i][j] address
	movq %rax, %r8
	imulq %r13, %r8       # r8 = i * nj
	addq %rcx, %r8        # r8 = i * nj + j
	sall $3, %r8          # r8 = (i * nj + j) * 8
	addq %rbx, %r8        # r8 = &C[i][j]

	# Load C[i][j], add, store
	movsd (%r8), %xmm7
	addsd %xmm6, %xmm7
	movsd %xmm7, (%r8)

	incl %rcx
	jmp .j_loop_acc

.done_j_acc:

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
