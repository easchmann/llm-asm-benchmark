	.text
	.globl trmm
	.type trmm,@function

trmm:
	# Arguments (System V, x86-64):
	# %rdi = m
	# %rsi = n
	# %xmm0 = alpha
	# %rdx = A
	# %rcx = B

	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	# We will use:
	# %r8  = m (loop bound for k and i)
	# %r9  = n (loop bound for j)
	# %r10 = i (row index of B)
	# %r11 = j (column index of B)
	# %r12 = k (index for k loop)
	# %r13 = A base
	# %r14 = B base
	# %r15 = A row stride = m*8

	movq %rdi, %r8        # r8 = m
	movq %rsi, %r9        # r9 = n
	movq %rdx, %r13       # r13 = A
	movq %rcx, %r14       # r14 = B
	movq %r8, %r15
	sall $3, %r15         # r15 = m * 8 (row stride in bytes)

	# i loop: i = 0 to m-1
	movq $0, %r10         # i = 0

.L_i_loop:
	# For this row i, we need to process all columns j
	# First, compute the sum for each element B[i][j]
	# sum_j = B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j]
	
	# Pointer to B[i][0]
	movq %r14, %rax
	movq %r10, %rbx
	mulq %r9              # rbx = i * n
	sall $3, %rbx         # rbx = i * n * 8
	addq %rax, %rbx       # rbx = &B[i][0]
	
	# j loop: j = 0 to n-1
	movq $0, %r11         # j = 0

	# We'll process columns in a loop. For each j:
	#   acc = B[i][j]
	#   for k = i+1 to m-1:
	#       acc += A[k][i] * B[k][j]
	#   B[i][j] = alpha * acc

.L_j_loop:
	# Load B[i][j]
	movq %rbx, %rax
	movq %r11, %rcx
	sall $3, %rcx         # rcx = j * 8
	addq %rax, %rcx       # rcx = &B[i][j]
	movsd (%rcx), %xmm0   # Wait, %xmm0 holds alpha. Need to save alpha.

	# Oops, I need to save alpha. Let me restructure.
	# Let me reload alpha from stack or use a different register.
	# Actually, let me save alpha on the stack at the beginning.

	# Let me redo this more carefully.

	# I'll restart the function body with proper register usage.

	# Actually, let me just save alpha on stack.

	jmp .L_done_early     # This won't work. Let me rewrite properly.

.L_done_early:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	movq %rbp, %rsp
	popq %rbp
	ret

	# Let me write the whole thing fresh.

# I'll rewrite the entire function.

	.text
	.globl trmm
	.type trmm,@function

trmm:
	# Save callee-saved registers and set up frame
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Save alpha (xmm0) on stack since we'll need it throughout
	movsd %xmm0, -8(%rsp)

	# %rdi = m, %rsi = n, %rdx = A, %rcx = B
	movq %rdi, %r8        # r8 = m
	movq %rsi, %r9        # r9 = n
	movq %rdx, %r13       # r13 = A
	movq %rcx, %r14       # r14 = B
	movq %r8, %r15
	sall $3, %r15         # r15 = m * 8 (row stride for A)

	# i = 0
	movq $0, %r10

.L_i_loop:
	cmpq %r8, %r10
	jge .L_end_i

	# r10 = i
	# Compute base of B[i]: B + i*n*8
	movq %r14, %rax
	movq %r10, %rbx
	mulq %r9
	sall $3, %rbx         # rbx = i * n * 8
	addq %rax, %rbx       # rbx = &B[i][0]

	# j = 0
	movq $0, %r11

.L_j_loop:
	cmpq %r9, %r11
	jge .L_next_i

	# &B[i][j] = rbx + j*8
	movq %rbx, %rax
	movq %r11, %rcx
	sall $3, %rcx
	addq %rax, %rcx       # rcx = &B[i][j]

	# acc = B[i][j]
	movsd (%rcx), %xmm0

	# k loop: k = i+1 to m-1
	movq %r10, %r12
	incl %r12             # r12 = i+1

.L_k_loop:
	cmpq %r8, %r12
	jge .L_after_k

	# A[k][i]: A is m x m row-major, element (k,i) at A + k*m + i
	# = r13 + k*8*m + i*8
	movq %r12, %rax
	movq %r15, %rbx       # rbx = m*8
	mulq %rax             # rbx = k * m * 8  (wait, mulq %rax uses %rax as multiplier)
	# Actually: movq %r15, %rax; mulq %r12  -> rdx:rax = r15 * r12
	movq %r15, %rax
	mulq %r12             # rax = k * (m*8) = k * m * 8
	movq %r10, %rbx
	sall $3, %rbx         # rbx = i * 8
	addq %rbx, %rax       # rax = k*m*8 + i*8
	addq %r13, %rax       # rax = &A[k][i]

	movsd (%rax), %xmm1

	# B[k][j]: B is m x n row-major, element (k,j) at B + k*n + j
	movq %r12, %rbx
	movq %r9, %rax
	mulq %rbx             # rax = k * n
	movq %r11, %rbx
	sall $3, %rax         # Wait, need k*n*8 + j*8
	# Let me redo: k*n*8 + j*8
	movq %r12, %rbx
	movq %r9, %rax
	mulq %rbx             # rax = k * n
	sall $3, %rax         # rax = k * n * 8
	movq %r11, %rbx
	sall $3, %rbx         # rbx = j * 8
	addq %rbx, %rax       # rax = k*n*8 + j*8
	addq %r14, %rax       # rax = &B[k][j]

	movsd (%rax), %xmm2

	# acc += A[k][i] * B[k][j]
	mulpd %xmm2, %xmm1
	addsd %xmm1, %xmm0

	incl %r12
	jmp .L_k_loop

.L_after_k:
	# B[i][j] = alpha * acc
	movsd -8(%rsp), %xmm1
	mulpd %xmm1, %xmm0
	movsd %xmm0, (%rcx)

	incl %r11
	jmp .L_j_loop

.L_next_i:
	incl %r10
	jmp .L_i_loop

.L_end_i:
	# Restore
	addq $8, %rsp         # remove saved alpha
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	movq %rbp, %rsp
	popq %rbp
	ret

	.size trmm, .-trmm
