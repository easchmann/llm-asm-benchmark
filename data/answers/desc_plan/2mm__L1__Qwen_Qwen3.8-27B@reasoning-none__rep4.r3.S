	.text
	.globl mm2
	.type mm2, @function

mm2:
	pushq   %rbp
	movq    %rsp, %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r10
	pushq   %r11
	pushq   %r8
	pushq   %r9
	subq    $16, %rsp

	# Save arguments to stack
	movq    %rdi, -16(%rbp)    # ni
	movq    %rsi, -24(%rbp)    # nj
	movq    %rdx, -32(%rbp)    # nk
	movq    %rcx, -40(%rbp)    # nl
	movq    %r8,  -48(%rbp)    # alpha
	movq    %r9,  -56(%rbp)    # beta
	movq    24(%rbp), -64(%rbp)  # tmp
	movq    32(%rbp), -72(%rbp)  # A
	movq    40(%rbp), -80(%rbp)  # B
	movq    48(%rbp), -88(%rbp)  # C
	movq    56(%rbp), -96(%rbp)  # D

	# Load pointers
	movq    -64(%rbp), %rbx   # rbx = tmp
	movq    -72(%rbp), %r12   # r12 = A
	movq    -80(%rbp), %r13   # r13 = B
	movq    -88(%rbp), %r14   # r14 = C
	movq    -96(%rbp), %r15   # r15 = D

	# Load alpha and beta into XMM registers
	movsd   -48(%rbp), %xmm0  # alpha
	movsd   -56(%rbp), %xmm1  # beta

	# Phase 1: tmp = alpha * (A * B)
	# Outer loop i = 0 to ni-1
	movq    -16(%rbp), %r8     # r8 = ni
	movq    $0, %r9           # r9 = i (counter)
.L_p1_i:
	cmpq    %r8, %r9
	je      .L_p1_end

	# ptrA = A + i * nk * 8
	movq    -32(%rbp), %rax   # nk
	imulq   %r9, %rax
	leaq    (%r12, %rax, 8), %rsi   # rsi = ptrA

	# ptrT = tmp + i * nj * 8
	movq    -24(%rbp), %rax   # nj
	imulq   %r9, %rax
	leaq    (%rbx, %rax, 8), %rdx   # rdx = ptrT

	# Initialize tmp row to zero
	movq    -24(%rbp), %rax   # nj
	movq    $0, %rcx
.L_p1_init:
	cmpq    %rax, %rcx
	je      .L_p1_init_end
	movsd   $0.0, (%rdx, %rcx, 8)
	incq    %rcx
	jmp     .L_p1_init
.L_p1_init_end:

	# Inner loop k = 0 to nk-1
	movq    $0, %r10          # r10 = k
.L_p1_k:
	movq    -32(%rbp), %rax   # nk
	cmpq    %rax, %r10
	je      .L_p1_k_end

	# a_k = A[i][k]
	movsd   (%rsi, %r10, 8), %xmm4   # A[i][k]

	# ptrB_k = B + k * nj * 8
	movq    -24(%rbp), %rax   # nj
	imulq   %r10, %rax
	leaq    (%r13, %rax, 8), %rcx   # rcx = ptrB_k

	# Inner-inner loop j = 0 to nj-1
	movq    $0, %r11          # r11 = j
.L_p1_j:
	movq    -24(%rbp), %rax   # nj
	cmpq    %rax, %r11
	je      .L_p1_j_end

	# B_kj = B[k][j]
	movsd   (%rcx, %r11, 8), %xmm5   # B[k][j]
	# tmp[i][j] += A[i][k] * B[k][j]
	vmulsd  %xmm4, %xmm5, %xmm5
	movsd   (%rdx, %r11, 8), %xmm6
	vaddsd  %xmm5, %xmm6, %xmm6
	movsd   %xmm6, (%rdx, %r11, 8)

	incq    %r11
	jmp     .L_p1_j
.L_p1_j_end:

	incq    %r10
	jmp     .L_p1_k
.L_p1_k_end:

	# Multiply tmp row by alpha
	movq    -24(%rbp), %rax   # nj
	movq    $0, %rcx
.L_p1_alpha:
	cmpq    %rax, %rcx
	je      .L_p1_alpha_end
	movsd   (%rdx, %rcx, 8), %xmm2
	vmulsd  %xmm0, %xmm2, %xmm2
	movsd   %xmm2, (%rdx, %rcx, 8)
	incq    %rcx
	jmp     .L_p1_alpha
.L_p1_alpha_end:

	incq    %r9
	jmp     .L_p1_i
.L_p1_end:

	# Phase 2: D = beta * D + tmp * C
	# Outer loop i = 0 to ni-1
	movq    -16(%rbp), %r8     # r8 = ni
	movq    $0, %r9           # r9 = i (counter)
.L_p2_i:
	cmpq    %r8, %r9
	je      .L_p2_end

	# ptrT = tmp + i * nj * 8
	movq    -24(%rbp), %rax   # nj
	imulq   %r9, %rax
	leaq    (%rbx, %rax, 8), %rdx   # rdx = ptrT

	# ptrD = D + i * nl * 8
	movq    -40(%rbp), %rax   # nl
	imulq   %r9, %rax
	leaq    (%r15, %rax, 8), %rcx   # rcx = ptrD

	# Initialize D row to beta * D
	movq    -40(%rbp), %rax   # nl
	movq    $0, %r10
.L_p2_init:
	cmpq    %rax, %r10
	je      .L_p2_init_end
	movsd   (%rcx, %r10, 8), %xmm2
	vmulsd  %xmm1, %xmm2, %xmm2
	movsd   %xmm2, (%rcx, %r10, 8)
	incq    %r10
	jmp     .L_p2_init
.L_p2_init_end:

	# Inner loop k = 0 to nj-1
	movq    $0, %r11          # r11 = k
.L_p2_k:
	movq    -24(%rbp), %rax   # nj
	cmpq    %rax, %r11
	je      .L_p2_k_end

	# t_k = tmp[i][k]
	movsd   (%rdx, %r11, 8), %xmm4   # tmp[i][k]

	# ptrC_k = C + k * nl * 8
	movq    -40(%rbp), %rax   # nl
	imulq   %r11, %rax
	leaq    (%r14, %rax, 8), %r12   # r12 = ptrC_k

	# Inner-inner loop j = 0 to nl-1
	movq    $0, %r10          # r10 = j
.L_p2_j:
	movq    -40(%rbp), %rax   # nl
	cmpq    %rax, %r10
	je      .L_p2_j_end

	# C_kj = C[k][j]
	movsd   (%r12, %r10, 8), %xmm5   # C[k][j]
	# D[i][j] += tmp[i][k] * C[k][j]
	vmulsd  %xmm4, %xmm5, %xmm5
	movsd   (%rcx, %r10, 8), %xmm6
	vaddsd  %xmm5, %xmm6, %xmm6
	movsd   %xmm6, (%rcx, %r10, 8)

	incq    %r10
	jmp     .L_p2_j
.L_p2_j_end:

	incq    %r11
	jmp     .L_p2_k
.L_p2_k_end:

	incq    %r9
	jmp     .L_p2_i
.L_p2_end:

	leave
	addq    $16, %rsp
	popq    %r9
	popq    %r8
	popq    %r11
	popq    %r10
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	ret

	.section .note.GNU-stack,"",@progbits
