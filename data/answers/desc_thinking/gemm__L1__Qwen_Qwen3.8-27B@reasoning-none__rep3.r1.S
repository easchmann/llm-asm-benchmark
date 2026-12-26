	.text
	.globl gemm
	.type gemm, @function
	.align 16

gemm:
	# System V ABI:
	# rdi = ni
	# rsi = nj
	# rdx = nk
	# xmm0 = alpha
	# xmm1 = beta
	# rcx = C
	# r8  = A
	# r9  = B

	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# 6 pushes = 48 bytes. 48 mod 16 = 0, so rsp remains 16-aligned.

	# Save arguments to callee-saved / convenient registers
	movq %rdi, %r12   # r12 = ni
	movq %rsi, %r13   # r13 = nj
	movq %rdx, %r14   # r14 = nk
	movq %rcx, %r15   # r15 = C
	movq %r8,  %rbx   # rbx = A
	movq %r9,  %r11   # r11 = B

	# Save alpha and beta
	movsd %xmm0, %xmm4   # xmm4 = alpha
	movsd %xmm1, %xmm5   # xmm5 = beta

	# Loop variables:
	# r10 = i
	# rax, rcx, rdx = temps
	# r9, r8 = inner loop counters

	movq $0, %r10        # i = 0

outer_loop:
	cmpq %r12, %r10
	je outer_end

	# Compute row pointers for this i
	# c_row = C + i * nj
	# a_row = A + i * nk

	# c_row
	movq %r10, %rax
	mulq %r13, %rax      # rax = i * nj
	movq %r15, %rcx
	addq %rax, %rcx      # rcx = C + i*nj = c_row

	# a_row
	movq %r10, %rax
	mulq %r14, %rax      # rax = i * nk
	movq %rbx, %rdx
	addq %rax, %rdx      # rdx = A + i*nk = a_row

	# Scale C[i][j] by beta for all j
	movq $0, %r9         # j = 0
scale_c:
	cmpq %r13, %r9
	je scale_c_done
	movsd (%rcx,%r9,8), %xmm0
	mulsd %xmm5, %xmm0
	movsd %xmm0, (%rcx,%r9,8)
	addq $1, %r9
	jmp scale_c
scale_c_done:

	# K loop: for k = 0 to nk-1
	movq $0, %r8         # k = 0

k_loop:
	cmpq %r14, %r8
	je k_loop_done

	# Load A[i][k]
	# a_row is in rdx, A[i][k] = *(a_row + k*8)
	movsd (%rdx,%r8,8), %xmm7    # xmm7 = A[i][k]
	mulsd %xmm4, %xmm7           # xmm7 = alpha * A[i][k]

	# B[k][j]: b_row = B + k * nj
	movq %r8, %rax
	mulq %r13, %rax      # rax = k * nj
	movq %r11, %rax      # This is wrong! Let me fix.

	# Recompute: b_row = B + k * nj
	movq %r8, %rax
	imulq %r13, %rax     # rax = k * nj
	addq %r11, %rax      # rax = B + k*nj = b_row

	# J loop: for j = 0 to nj-1
	movq $0, %r9         # j = 0

j_loop:
	cmpq %r13, %r9
	je j_loop_done
	# C[i][j] += xmm7 * B[k][j]
	movsd (%rax,%r9,8), %xmm0    # xmm0 = B[k][j]
	mulsd %xmm7, %xmm0           # xmm0 = xmm7 * B[k][j]
	movsd (%rcx,%r9,8), %xmm1    # xmm1 = C[i][j]
	addsd %xmm0, %xmm1           # xmm1 = C[i][j] + xmm7*B[k][j]
	movsd %xmm1, (%rcx,%r9,8)
	addq $1, %r9
	jmp j_loop
j_loop_done:

	addq $1, %r8
	jmp k_loop
k_loop_done:

	addq $1, %r10
	jmp outer_loop

outer_end:
	addq $48, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret
	.size gemm, .-gemm
