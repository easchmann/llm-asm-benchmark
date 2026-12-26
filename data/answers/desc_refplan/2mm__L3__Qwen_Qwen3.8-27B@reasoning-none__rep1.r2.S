	.text
	.globl mm2
	.type mm2, @function

mm2:
	pushq   %rbx
	pushq   %rbp
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	# After pushes, stack layout:
	# 0(%rsp)  = saved rbx
	# 8(%rsp)  = saved rbp
	# 16(%rsp) = saved r12
	# 24(%rsp) = saved r13
	# 32(%rsp) = saved r14
	# 40(%rsp) = saved r15
	# 48(%rsp) = return address
	# 56(%rsp) = B
	# 64(%rsp) = C
	# 72(%rsp) = D

	movq    56(%rsp), %r10    # B
	movq    64(%rsp), %r11    # C
	movq    72(%rsp), %r12    # D

	# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A
	# xmm0=alpha, xmm1=beta

	# Phase 1: tmp = alpha * A * B
	# For each row i of tmp:
	#   Zero out tmp[i][:]
	#   For each k:
	#     s = alpha * A[i][k]
	#     For each j: tmp[i][j] += s * B[k][j]

	movq    $0, %rbx           # i = 0
L_phase1_outer:
	cmpq    %rdi, %rbx
	jge     L_phase1_done

	# Compute pointers for row i
	movq    %rbx, %rax
	imulq   %rsi, %rax         # rax = i * nj
	leaq    (%r8,%rax,8), %r13 # r13 = &tmp[i][0]

	movq    %rbx, %rax
	imulq   %rdx, %rax         # rax = i * nk
	leaq    (%r9,%rax,8), %r14 # r14 = &A[i][0]

	# Zero out tmp row i
	movq    $0, %rax           # j = 0
L_zero_row:
	cmpq    %rsi, %rax
	jge     L_zero_row_done
	movl    $0, (%r13,%rax,8)  # store 0 as double (4 bytes zero is fine for double)
	addq    $1, %rax
	jmp     L_zero_row
L_zero_row_done:

	# k loop
	movq    $0, %rbp           # k = 0
L_phase1_k_loop:
	cmpq    %rdx, %rbp
	jge     L_phase1_k_done

	# Load A[i][k] and multiply by alpha
	movsd   (%r14,%rbp,8), %xmm2   # xmm2 = A[i][k]
	mulsd   %xmm0, %xmm2           # xmm2 = alpha * A[i][k]

	# Compute pointer to B row k
	movq    %rbp, %rax
	imulq   %rsi, %rax             # rax = k * nj
	leaq    (%r10,%rax,8), %r15   # r15 = &B[k][0]

	# j loop: tmp[i][j] += xmm2 * B[k][j]
	movq    $0, %rax              # j = 0
L_phase1_j_loop:
	cmpq    %rsi, %rax
	jge     L_phase1_j_done
	movsd   (%r15,%rax,8), %xmm3  # xmm3 = B[k][j]
	mulsd   %xmm2, %xmm3          # xmm3 = (alpha * A[i][k]) * B[k][j]
	movsd   %xmm3, %xmm5          # xmm5 = xmm3
	addsd   (%r13,%rax,8), %xmm5  # xmm5 = tmp[i][j] + xmm3
	movsd   %xmm5, (%r13,%rax,8)  # tmp[i][j] = xmm5
	addq    $1, %rax
	jmp     L_phase1_j_loop
L_phase1_j_done:

	addq    $1, %rbp
	jmp     L_phase1_k_loop
L_phase1_k_done:

	addq    $1, %rbx
	jmp     L_phase1_outer
L_phase1_done:

	# Phase 2: D = beta * D + tmp * C
	# For each row i of D:
	#   Scale D[i][:] by beta
	#   For each j:
	#     t = tmp[i][j]
	#     For each l: D[i][l] += t * C[j][l]

	movq    $0, %rbx             # i = 0
L_phase2_outer:
	cmpq    %rdi, %rbx
	jge     L_phase2_done

	# Compute pointers for row i
	movq    %rbx, %rax
	imulq   %rsi, %rax            # rax = i * nj
	leaq    (%r8,%rax,8), %r13    # r13 = &tmp[i][0]

	movq    %rbx, %rax
	imulq   %rcx, %rax            # rax = i * nl
	leaq    (%r12,%rax,8), %r14   # r14 = &D[i][0]

	# Scale D row by beta
	movq    $0, %rax              # l = 0
L_scale_d:
	cmpq    %rcx, %rax
	jge     L_scale_d_done
	movsd   (%r14,%rax,8), %xmm5  # xmm5 = D[i][l]
	mulsd   %xmm1, %xmm5          # xmm5 = beta * D[i][l]
	movsd   %xmm5, (%r14,%rax,8)  # D[i][l] = xmm5
	addq    $1, %rax
	jmp     L_scale_d
L_scale_d_done:

	# j loop: for each j in 0..nj-1
	movq    $0, %rbp             # j = 0
L_phase2_j_loop:
	cmpq    %rsi, %rbp
	jge     L_phase2_j_done

	# Load tmp[i][j]
	movsd   (%r13,%rbp,8), %xmm2 # xmm2 = tmp[i][j]

	# Compute pointer to C row j
	movq    %rbp, %rax
	imulq   %rcx, %rax            # rax = j * nl
	leaq    (%r11,%rax,8), %r15   # r15 = &C[j][0]

	# l loop: D[i][l] += xmm2 * C[j][l]
	movq    $0, %rax              # l = 0
L_phase2_l_loop:
	cmpq    %rcx, %rax
	jge     L_phase2_l_done
	movsd   (%r15,%rax,8), %xmm3  # xmm3 = C[j][l]
	mulsd   %xmm2, %xmm3          # xmm3 = tmp[i][j] * C[j][l]
	movsd   %xmm3, %xmm5          # xmm5 = xmm3
	addsd   (%r14,%rax,8), %xmm5  # xmm5 = D[i][l] + xmm3
	movsd   %xmm5, (%r14,%rax,8)  # D[i][l] = xmm5
	addq    $1, %rax
	jmp     L_phase2_l_loop
L_phase2_l_done:

	addq    $1, %rbp
	jmp     L_phase2_j_loop
L_phase2_j_done:

	addq    $1, %rbx
	jmp     L_phase2_outer
L_phase2_done:

	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbp
	popq    %rbx
	ret

	.size mm2, .-mm2
