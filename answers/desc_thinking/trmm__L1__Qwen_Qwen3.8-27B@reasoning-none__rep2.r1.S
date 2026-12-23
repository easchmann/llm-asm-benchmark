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

	# Save alpha (xmm0) on stack since we'll need it throughout
	# Current rsp after pushes: rbp + 40 bytes below original rsp
	# Let's just use a stack slot relative to rbp
	# After: push rbp, push rbx, r12, r13, r14, r15, r11
	# rsp is now at rbp - 40 (since we pushed 6 64-bit regs after rbp)
	# Actually: 
	#   push rbp  -> rsp -= 8, rbp saved
	#   push rbx  -> rsp -= 8
	#   push r12  -> rsp -= 8
	#   push r13  -> rsp -= 8
	#   push r14  -> rsp -= 8
	#   push r15  -> rsp -= 8
	#   push r11  -> rsp -= 8
	# So alpha goes at rsp - 8, which is rbp - 48

	movsd %xmm0, -48(%rbp)    # save alpha

	# %rdi = m, %rsi = n, %rdx = A, %rcx = B
	movq %rdi, %r8             # r8 = m
	movq %rsi, %r9             # r9 = n
	movq %rdx, %r13            # r13 = A
	movq %rcx, %r14            # r14 = B

	# r15 = m * 8 (row stride for A in bytes)
	movq %r8, %r15
	sall $3, %r15              # r15 = m * 8

	# i = 0
	movq $0, %r10              # r10 = i

.L_i_loop:
	cmpq %r8, %r10
	jge .L_end_i

	# r10 = i
	# Compute base of B[i]: B + i*n*8
	movq %r10, %rbx
	mulq %r9                   # rbx = i * n
	sall $3, %rbx              # rbx = i * n * 8
	addq %r14, %rbx            # rbx = &B[i][0]

	# j = 0
	movq $0, %r11              # r11 = j

.L_j_loop:
	cmpq %r9, %r11
	jge .L_next_i

	# &B[i][j] = rbx + j*8
	# Compute offset: j * 8
	movq %r11, %rax
	sall $3, %rax              # rax = j * 8
	addq %rbx, %rax            # rax = &B[i][j]

	# acc = B[i][j]
	movsd (%rax), %xmm0

	# k loop: k = i+1 to m-1
	movq %r10, %r12
	incl %r12                  # r12 = i+1

.L_k_loop:
	cmpq %r8, %r12
	jge .L_after_k

	# A[k][i]: A is m x m row-major, element (k,i) at A + k*m + i
	# byte offset = k * (m * 8) + i * 8
	movq %r12, %rax
	mulq %r15                  # rax = k * m * 8
	movq %r10, %rbx
	sall $3, %rbx              # rbx = i * 8
	addq %rbx, %rax            # rax = k*m*8 + i*8
	addq %r13, %rax            # rax = &A[k][i]

	movsd (%rax), %xmm1

	# B[k][j]: B is m x n row-major, element (k,j) at B + k*n + j
	# byte offset = k * n * 8 + j * 8
	movq %r12, %rbx
	mulq %r9                   # rbx = k * n
	sall $3, %rbx              # rbx = k * n * 8
	movq %r11, %rax
	sall $3, %rax              # rax = j * 8
	addq %rax, %rbx            # rbx = k*n*8 + j*8
	addq %r14, %rbx            # rbx = &B[k][j]

	movsd (%rbx), %xmm2

	# acc += A[k][i] * B[k][j]
	mulpd %xmm2, %xmm1
	addsd %xmm1, %xmm0

	incl %r12
	jmp .L_k_loop

.L_after_k:
	# B[i][j] = alpha * acc
	movsd -48(%rbp), %xmm1
	mulpd %xmm1, %xmm0
	movsd %xmm0, (%rax)       # rax still holds &B[i][j]

	incl %r11
	jmp .L_j_loop

.L_next_i:
	incl %r10
	jmp .L_i_loop

.L_end_i:
	# Restore
	popq %r11
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size trmm, .-trmm
