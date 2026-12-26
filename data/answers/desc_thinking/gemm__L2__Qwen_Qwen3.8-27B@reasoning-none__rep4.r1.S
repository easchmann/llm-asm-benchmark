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

	# Assign registers:
	# r12 = ni, r13 = nj, r14 = nk
	# r15 = i (row of A and C)
	# rbx = j (col of B and C)
	# r10 = k (dot product index)
	# r11 = helper for address computation

	mov %rdi, %r12    # r12 = ni
	mov %rsi, %r13    # r13 = nj
	mov %rdx, %r14    # r14 = nk

	movq $0, %r15     # i = 0

.Louter_loop:
	cmpq %r12, %r15
	jge .Ldone        # if i >= ni, done

	# For row i, precompute base offsets
	# A row i starts at A + i * nk * 8
	# C row i starts at C + i * nj * 8

	movq $0, %rbx     # j = 0

.Lmid_loop:
	cmpq %r13, %rbx
	jge .Lnext_i      # if j >= nj, go to next i

	# Compute dot product of A[i,:] and B[:,j]
	# sum = 0
	movsd $0.0, %xmm3

	movq $0, %r10     # k = 0

.Linner_loop:
	cmpq %r14, %r10
	jge .Lend_inner

	# Load A[i][k] = A + (i * nk + k) * 8
	# Compute index: i * nk + k
	mov %r15, %r11
	imul %r14, %r11
	add %r10, %r11
	movsd (%r8, %r11, 8), %xmm4

	# Load B[k][j] = B + (k * nj + j) * 8
	# Compute index: k * nj + j
	mov %r10, %r11
	imul %r13, %r11
	add %rbx, %r11
	movsd (%r9, %r11, 8), %xmm5

	# Multiply and accumulate
	mulsd %xmm5, %xmm4
	addsd %xmm4, %xmm3

	incl %r10
	jmp .Linner_loop

.Lend_inner:
	# Load C[i][j] = C + (i * nj + j) * 8
	mov %r15, %r11
	imul %r13, %r11
	add %rbx, %r11
	movsd (%rcx, %r11, 8), %xmm2

	# C[i][j] = alpha * sum + beta * C[i][j]
	# xmm0 = alpha, xmm1 = beta, xmm3 = sum, xmm2 = old C[i][j]
	mulsd %xmm0, %xmm3
	mulsd %xmm1, %xmm2
	addsd %xmm2, %xmm3

	# Store back to C[i][j]
	mov %r15, %r11
	imul %r13, %r11
	add %rbx, %r11
	movsd %xmm3, (%rcx, %r11, 8)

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
