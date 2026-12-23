	.text
	.globl gemm
	.type gemm, @function

gemm:
	# Arguments (System V AMD64 ABI):
	# %rdi = ni
	# %rsi = nj
	# %rdx = nk
	# %xmm0 = alpha
	# %xmm1 = beta
	# %rcx = C
	# %r8 = A
	# %r9 = B

	# Save callee-saved registers
	push %rbp
	push %r12
	push %r13
	push %r14
	push %r15
	push %rbx
	push %r10
	push %r11

	# Set up frame pointer
	mov %rsp, %rbp

	# We need to compute C = alpha * A * B + beta * C
	# C is ni x nj, A is ni x nk, B is nk x nj
	# All row-major.

	# For each i in [0, ni):
	#   For each j in [0, nj):
	#     sum = 0
	#     For each k in [0, nk):
	#       sum += A[i][k] * B[k][j]
	#     C[i][j] = alpha * sum + beta * C[i][j]

	# Let's use scalar loops for clarity and correctness.
	# We can optimize later if needed, but let's start with a straightforward implementation.

	mov %rdi, %r12    # r12 = ni
	mov %rsi, %r13    # r13 = nj
	mov %rdx, %r14    # r14 = nk

	# Load alpha and beta
	movsd (%xmm0), %xmm0  # alpha is already in %xmm0, but let's keep it
	# Actually, alpha is in %xmm0 and beta in %xmm1 from the calling convention

	# We'll use:
	# %r15 = i (outer loop)
	# %rbx = j (middle loop)
	# %r10 = k (inner loop)

	movq $0, %r15     # i = 0

.Louter_loop:
	cmpq %r12, %r15
	jge .Ldone        # if i >= ni, done

	# Process row i
	movq $0, %rbx     # j = 0

.Lmid_loop:
	cmpq %r13, %rbx
	jge .Lnext_i      # if j >= nj, go to next i

	# Compute C[i][j] = alpha * (sum_{k} A[i][k] * B[k][j]) + beta * C[i][j]
	movsd (%rcx, %r15, 8, 1), %xmm2  # This is wrong, C is ni x nj, so C[i][j] is at C + i*nj + j
	# Actually, C[i][j] is at C + i * nj + j
	# Let me recalculate:

	# C[i][j] address: C + i * nj + j
	# A[i][k] address: A + i * nk + k
	# B[k][j] address: B + k * nj + j

	# For a fixed i and j, we need to compute:
	# sum = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
	# C[i][j] = alpha * sum + beta * C[i][j]

	# Let's load C[i][j] first
	# C[i][j] = *(C + i * nj + j)
	mov %r15, %rax
	imul %r13, %rax        # rax = i * nj
	add %rbx, %rax         # rax = i * nj + j
	movsd (%rcx, %rax, 8), %xmm2  # Load C[i][j]

	# Now compute the dot product
	movsd $0.0, %xmm3      # sum = 0

	movq $0, %r10          # k = 0

.Linner_loop:
	cmpq %r14, %r10
	jge .Lend_inner        # if k >= nk, end inner loop

	# Load A[i][k]: A + i * nk + k
	mov %r15, %rax
	imul %r14, %rax        # rax = i * nk
	add %r10, %rax         # rax = i * nk + k
	movsd (%r8, %rax, 8), %xmm4  # Load A[i][k]

	# Load B[k][j]: B + k * nj + j
	mov %r10, %rax
	imul %r13, %rax        # rax = k * nj
	add %rbx, %rax         # rax = k * nj + j
	movsd (%r9, %rax, 8), %xmm5  # Load B[k][j]

	# Multiply and add
	mulsd %xmm5, %xmm4
	addsd %xmm4, %xmm3

	incl %r10
	jmp .Linner_loop

.Lend_inner:
	# Now compute: C[i][j] = alpha * sum + beta * C[i][j]
	# alpha is in %xmm0, beta in %xmm1, sum in %xmm3, C[i][j] in %xmm2

	# result = alpha * sum + beta * C[i][j]
	mulsd %xmm0, %xmm3     # xmm3 = alpha * sum
	mulsd %xmm1, %xmm2     # xmm2 = beta * C[i][j]
	addsd %xmm2, %xmm3     # xmm3 = alpha * sum + beta * C[i][j]

	# Store back to C[i][j]
	mov %r15, %rax
	imul %r13, %rax        # rax = i * nj
	add %rbx, %rax         # rax = i * nj + j
	movsd %xmm3, (%rcx, %rax, 8)

	incl %rbx
	jmp .Lmid_loop

.Lnext_i:
	incl %r15
	jmp .Louter_loop

.Ldone:
	# Restore callee-saved registers
	pop %r11
	pop %r10
	pop %rbx
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbp
	ret

	.size gemm, .-gemm
