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
	movq    56(%rsp), %r10    # B
	movq    64(%rsp), %r11    # C
	movq    72(%rsp), %r12    # D
	# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A
	# xmm0=alpha, xmm1=beta

	# Phase 1: tmp = alpha * A * B
	# tmp is ni x nj, A is ni x nk, B is nk x nj

	# We'll process row i of tmp = row i of A times B, scaled by alpha
	# For each i:
	#   tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
	# Then Phase 2: D = beta*D + tmp * C

	# Let's set up:
	# rbx = i (row index for tmp/A)
	# r13 = pointer to tmp row i
	# r14 = pointer to A row i
	# rbp = k (inner loop for phase 1)
	# r15 = pointer to B row k
	# rax = j (column in phase 1)

	movq    %rdi, %rbx
	movq    %r9, %r14       # r14 = A base
	movq    %r8, %r13       # r13 = tmp base
	movq    %rsi, %r11b     # save nj somewhere? No, rsi is still nj
	# Actually let me re-think register usage

	# Let me be more careful.
	# Arguments:
	# rdi = ni
	# rsi = nj
	# rdx = nk
	# rcx = nl
	# r8  = tmp
	# r9  = A
	# xmm0 = alpha
	# xmm1 = beta
	# 56(%rsp) = B
	# 64(%rsp) = C
	# 72(%rsp) = D

	movq    56(%rsp), %r10   # B
	movq    64(%rsp), %r11   # C
	movq    72(%rsp), %r12   # D

	# Phase 1: compute tmp = alpha * A * B
	# tmp[i][j] = alpha * sum_{k=0}^{nk-1} A[i][k] * B[k][j]
	#
	# Outer loop: i from 0 to ni-1
	#   Middle loop: k from 0 to nk-1
	#     Inner loop: j from 0 to nj-1
	#       tmp[i][j] += alpha * A[i][k] * B[k][j]
	#
	# We need to zero out tmp row first.

	# Let's use:
	# rbx = i
	# r14 = A base, will advance
	# r13 = tmp base, will advance
	# rbp = k
	# r15 = B base + k*nj*8, will be recomputed each k
	# rax = j

	# Actually, let me just do straightforward loops.

	# Zero tmp first? Or initialize per row.
	# Let's initialize each tmp row to zero as we go.

	movq    $0, %rbx           # i = 0
L_phase1_outer:
	cmpq    %rdi, %rbx
	jge     L_phase1_done

	# i is in rbx
	# tmp row i starts at r8 + rbx * nj * 8
	# A row i starts at r9 + rbx * nk * 8

	movq    %rbx, %r12
	imulq   %rsi, %r12        # r12 = i * nj
	leaq    (%r8,%r12,8), %r13  # r13 = &tmp[i][0]

	movq    %rbx, %r12
	imulq   %rdx, %r12        # r12 = i * nk
	leaq    (%r9,%r12,8), %r14  # r14 = &A[i][0]

	# Zero out tmp row i: nj doubles
	movq    %rsi, %rax        # j = 0
L_zero_row:
	cmpq    %rsi, %rax
	jge     L_zero_row_done
	movl    $0, (%r13,%rax,8)
	addq    $1, %rax
	jmp     L_zero_row
L_zero_row_done:

	# Now for each k, add alpha * A[i][k] * B[k][j] to tmp[i][j]
	movq    $0, %rbp          # k = 0
L_phase1_k_loop:
	cmpq    %rdx, %rbp
	jge     L_phase1_k_done

	# Load A[i][k]
	movsd   (%r14,%rbp,8), %xmm2  # alpha * A[i][k]
	mulsd   %xmm0, %xmm2         # xmm2 = alpha * A[i][k]
	
	# B row k: B + k * nj * 8
	movq    %rbp, %r12
	imulq   %rsi, %r12
	leaq    (%r10,%r12,8), %r15   # r15 = &B[k][0]

	# For each j: tmp[i][j] += xmm2 * B[k][j]
	movq    $0, %rax           # j = 0
L_phase1_j_loop:
	cmpq    %rsi, %rax
	jge     L_phase1_j_done
	movsd   (%r15,%rax,8), %xmm3  # B[k][j]
	mulsd   %xmm2, %xmm3          # alpha * A[i][k] * B[k][j]
	addsd   %xmm3, (%r13,%rax,8)  # tmp[i][j] += ...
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
	# D[i][l] = beta * D[i][l] + sum_{j=0}^{nj-1} tmp[i][j] * C[j][l]
	#
	# Outer loop: i from 0 to ni-1
	#   First scale D row by beta
	#   Then for each j: D[i][l] += tmp[i][j] * C[j][l] for all l

	movq    $0, %rbx           # i = 0
L_phase2_outer:
	cmpq    %rdi, %rbx
	jge     L_phase2_done

	# i is in rbx
	# tmp row i: r8 + i * nj * 8
	# D row i: r12 + i * nl * 8

	movq    %rbx, %r12
	imulq   %rsi, %r12
	leaq    (%r8,%r12,8), %r13   # r13 = &tmp[i][0]

	movq    %rbx, %r12
	imulq   %rcx, %r12
	leaq    (%r12,%r12,0), %rax  # temp, will redo
	# D row i: D + i * nl * 8
	movq    %rbx, %r12
	imulq   %rcx, %r12
	leaq    (%r12,%r12,0), %r14   # r14 will be &D[i][0], but I need r12 for D base... 

	# Wait, r12 is D base. Let me use a different register.
	# Let me use rbp for the D row pointer.
	# Actually let me just compute addresses directly.

	# Scale D row by beta
	movq    %rbx, %r12
	imulq   %rcx, %r12
	leaq    72(%rsp), %r14    # r14 = D base
	leaq    (%r14,%r12,8), %r14  # r14 = &D[i][0]

	# Scale D[i][l] by beta for all l
	movq    $0, %rax          # l = 0
L_scale_d:
	cmpq    %rcx, %rax
	jge     L_scale_d_done
	mulsd   %xmm1, (%r14,%rax,8)  # D[i][l] *= beta
	addq    $1, %rax
	jmp     L_scale_d
L_scale_d_done:

	# Now add tmp * C to D row i
	# For each j from 0 to nj-1:
	#   For each l from 0 to nl-1:
	#     D[i][l] += tmp[i][j] * C[j][l]

	movq    $0, %rbp          # j = 0
L_phase2_j_loop:
	cmpq    %rsi, %rbp
	jge     L_phase2_j_done

	# tmp[i][j]
	movsd   (%r13,%rbp,8), %xmm2   # xmm2 = tmp[i][j]

	# C row j: C + j * nl * 8
	movq    %rbp, %r12
	imulq   %rcx, %r12
	leaq    64(%rsp), %r15    # r15 = C base
	leaq    (%r15,%r12,8), %r15  # r15 = &C[j][0]

	# For each l: D[i][l] += xmm2 * C[j][l]
	movq    $0, %rax          # l = 0
L_phase2_l_loop:
	cmpq    %rcx, %rax
	jge     L_phase2_l_done
	movsd   (%r15,%rax,8), %xmm3  # C[j][l]
	mulsd   %xmm2, %xmm3          # tmp[i][j] * C[j][l]
	addsd   %xmm3, (%r14,%rax,8)  # D[i][l] += ...
	addq    $1, %rax
	jmp     L_phase2_l_loop
L_phase2_l_done:

	addq    $1, %rbp
	jmp     L_phase2_j_loop
L_phase2_j_done:

	addq    $1, %rbx
	jmp     L_phase2_outer
L_phase2_done:

	# Done
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbp
	popq    %rbx
	ret
