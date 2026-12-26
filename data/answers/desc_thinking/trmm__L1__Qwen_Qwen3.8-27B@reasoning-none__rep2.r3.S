	.text
	.globl trmm
	.type trmm,@function

trmm:
	# System V calling convention:
	# %rdi = m
	# %rsi = n
	# %xmm0 = alpha
	# %rdx = A
	# %rcx = B

	# Save callee-saved registers we will use
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	movq %rsp, %rbp

	# Save alpha on stack (xmm0)
	movsd %xmm0, -40(%rbp)

	# Load arguments into registers
	movq %rdi, %r15         # r15 = m
	movq %rsi, %r14         # r14 = n
	movq %rdx, %r13         # r13 = A
	movq %rcx, %r12         # r12 = B

	# Precompute m*8 (row stride for A in bytes)
	movq %r15, %rax
	salq $3, %rax            # rax = m * 8
	movq %rax, -48(%rbp)     # save for later use

	# i loop: i = 0 to m-1
	movq $0, %rax            # rax = i

.L_i_loop:
	cmpq %r15, %rax          # if i >= m, exit
	jge .L_end_i

	movq %rax, %rbx          # rbx = i

	# For each row i of B, we need to compute:
	# B[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
	# for all j = 0 to n-1

	# We can process all columns j at once for efficiency.
	# For a fixed i, we need to accumulate:
	# acc[j] = B[i][j] for j = 0..n-1
	# then for k = i+1 to m-1:
	#   acc[j] += A[k][i] * B[k][j] for all j
	# finally:
	#   B[i][j] = alpha * acc[j]

	# Load B[i][0..n-1] into xmm registers or use a temporary buffer.
	# Since n is variable, we'll loop over j.
	# But let's try to be efficient by processing multiple j at a time using SSE2.

	# Actually, let's do it column by column to keep it simple and correct.
	movq $0, %rdx            # rdx = j

.L_j_loop:
	cmpq %r14, %rdx          # if j >= n, go to next i
	jge .L_next_i

	# Compute &B[i][j] = B + (i*n + j) * 8
	movq %rbx, %rax
	imulq %r14, %rax         # rax = i * n
	addq %rdx, %rax          # rax = i * n + j
	salq $3, %rax            # rax = (i * n + j) * 8
	addq %r12, %rax          # rax = &B[i][j]

	# acc = B[i][j]
	movsd (%rax), %xmm0      # xmm0 = B[i][j]

	# k loop: k = i+1 to m-1
	movq %rbx, %rcx
	addq $1, %rcx            # rcx = k = i + 1

.L_k_loop:
	cmpq %r15, %rcx          # if k >= m, break
	jge .L_after_k

	# &A[k][i] = A + (k*m + i) * 8
	movq %rcx, %rax
	movq -48(%rbp), %r11     # r11 = m * 8
	imulq %r11, %rax         # rax = k * m * 8
	sarq $3, %rax            # rax = k * m
	addq %rbx, %rax          # rax = k * m + i
	salq $3, %rax            # rax = (k * m + i) * 8
	addq %r13, %rax          # rax = &A[k][i]

	movsd (%rax), %xmm1      # xmm1 = A[k][i]

	# &B[k][j] = B + (k*n + j) * 8
	movq %rcx, %rax
	imulq %r14, %rax         # rax = k * n
	addq %rdx, %rax          # rax = k * n + j
	salq $3, %rax            # rax = (k * n + j) * 8
	addq %r12, %rax          # rax = &B[k][j]

	movsd (%rax), %xmm2      # xmm2 = B[k][j]

	# acc += A[k][i] * B[k][j]
	mulpd %xmm2, %xmm1       # xmm1 = A[k][i] * B[k][j]
	addsd %xmm1, %xmm0       # xmm0 += A[k][i] * B[k][j]

	addq $1, %rcx
	jmp .L_k_loop

.L_after_k:
	# B[i][j] = alpha * acc
	movsd -40(%rbp), %xmm1   # xmm1 = alpha
	mulpd %xmm1, %xmm0       # xmm0 = alpha * acc

	# Store back to B[i][j]
	# Recompute &B[i][j]
	movq %rbx, %rax
	imulq %r14, %rax         # rax = i * n
	addq %rdx, %rax          # rax = i * n + j
	salq $3, %rax            # rax = (i * n + j) * 8
	addq %r12, %rax          # rax = &B[i][j]
	movsd %xmm0, (%rax)

	addq $1, %rdx            # j++
	jmp .L_j_loop

.L_next_i:
	addq $1, %rax            # i++
	jmp .L_i_loop

.L_end_i:
	# Epilogue: restore registers
	popq %rbx
	popq %r12
	popq %r13
	popq %r14
	popq %r15
	movq %rbp, %rsp
	popq %rbp
	ret

	.size trmm, .-trmm
