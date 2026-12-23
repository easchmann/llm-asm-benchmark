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
	pushq %r11
	pushq %r10
	pushq %rax

	# Save alpha (xmm0) on stack
	# rsp after 8 pushes (rbp, rbx, r12-r15, r11, r10, rax) = 9*8=72 below original
	# rbp = original rsp + 8
	# Let's just use a fixed offset from rbp. 
	# After push rbp, rbp = old rsp.
	# Then we pushed 8 more registers. So rsp = rbp - 64.
	# Let's save alpha at -72(%rbp) to be safe, or just use the current rsp.
	# Actually, let's just use -72(%rbp) for alpha.

	movsd %xmm0, -72(%rbp)    # save alpha

	# %rdi = m, %rsi = n, %rdx = A, %rcx = B
	movq %rdi, %r8             # r8 = m
	movq %rsi, %r9             # r9 = n
	movq %rdx, %r13            # r13 = A
	movq %rcx, %r14            # r14 = B

	# r15 = m * 8 (row stride for A in bytes)
	movq %r8, %r15
	salq $3, %r15              # r15 = m * 8

	# r10 = i
	movq $0, %r10              # r10 = i

.L_i_loop:
	cmpq %r8, %r10
	jge .L_end_i

	# r10 = i
	# Compute base of B[i]: B + i*n*8
	movq %r10, %rbx
	imulq %r9, %rbx            # rbx = i * n
	salq $3, %rbx              # rbx = i * n * 8
	addq %r14, %rbx            # rbx = &B[i][0]

	# r11 = j
	movq $0, %r11              # r11 = j

.L_j_loop:
	cmpq %r9, %r11
	jge .L_next_i

	# &B[i][j] = rbx + j*8
	# Compute offset: j * 8
	movq %r11, %rax
	salq $3, %rax              # rax = j * 8
	addq %rbx, %rax            # rax = &B[i][j]

	# acc = B[i][j]
	movsd (%rax), %xmm0

	# k loop: k = i+1 to m-1
	movq %r10, %r12
	addq $1, %r12              # r12 = i+1

.L_k_loop:
	cmpq %r8, %r12
	jge .L_after_k

	# A[k][i]: A is m x m row-major, element (k,i) at A + k*m + i
	# byte offset = k * (m * 8) + i * 8
	movq %r12, %rax
	imulq %r15, %rax           # rax = k * m * 8
	movq %r10, %rbx
	salq $3, %rbx              # rbx = i * 8
	addq %rbx, %rax            # rax = k*m*8 + i*8
	addq %r13, %rax            # rax = &A[k][i]

	movsd (%rax), %xmm1

	# B[k][j]: B is m x n row-major, element (k,j) at B + k*n + j
	# byte offset = k * n * 8 + j * 8
	movq %r12, %rbx
	imulq %r9, %rbx            # rbx = k * n
	salq $3, %rbx              # rbx = k * n * 8
	movq %r11, %rax
	salq $3, %rax              # rax = j * 8
	addq %rax, %rbx            # rbx = k*n*8 + j*8
	addq %r14, %rbx            # rbx = &B[k][j]

	movsd (%rbx), %xmm2

	# acc += A[k][i] * B[k][j]
	mulpd %xmm2, %xmm1
	addsd %xmm1, %xmm0

	addq $1, %r12
	jmp .L_k_loop

.L_after_k:
	# B[i][j] = alpha * acc
	movsd -72(%rbp), %xmm1
	mulpd %xmm1, %xmm0
	movsd %xmm0, (%rax)       # rax still holds &B[i][j]

	addq $1, %r11
	jmp .L_j_loop

.L_next_i:
	addq $1, %r10
	jmp .L_i_loop

.L_end_i:
	# Restore
	popq %rax
	popq %r10
	popq %r11
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size trmm, .-trmm
