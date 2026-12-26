	.text
	.globl mm2
	.p2align 4

mm2:
	# Save callee-saved registers
	pushq   %rbx
	pushq   %rbp
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	movq    %rsp, %rbp

	# Load B, C, D from stack
	movq    56(%rbp), %r10    # r10 = B
	movq    64(%rbp), %r11    # r11 = C
	movq    72(%rbp), %r12    # r12 = D

	# Save parameters
	movq    %rdi, %rbx        # rbx = ni
	movq    %rsi, %r13        # r13 = nj
	movq    %rdx, %r14        # r14 = nk
	movq    %rcx, %r15        # r15 = nl
	movq    %r8,  80(%rbp)    # tmp on stack
	movq    %r9,  88(%rbp)    # A on stack

	# Broadcast alpha and beta
	vbroadcastsd %xmm0, %ymm2  # ymm2 = alpha
	vbroadcastsd %xmm1, %ymm3  # ymm3 = beta

	# Precompute aligned values
	movq    %r13, %rax
	andq    $-4, %rax
	movq    %rax, 96(%rbp)     # nj_aligned4

	movq    %r15, %rax
	andq    $-4, %rax
	movq    %rax, 104(%rbp)    # nl_aligned4

	# ===== Phase 1: tmp = alpha * A * B =====
	xorl    %ecx, %ecx         # i = 0
.Lp1_i:
	cmpl    %ebx, %ecx
	jge     .Lp1_done

	# Compute pointers for row i
	movq    %r13, %rax         # nj
	imulq   %rcx, %rax
	shlq    $3, %rax
	movq    80(%rbp), %rdx     # tmp
	addq    %rax, %rdx         # rdx = &tmp[i][0]

	movq    88(%rbp), %rax     # A base
	movq    %r14, %r8          # r8 = nk
	imulq   %rcx, %r8
	shlq    $3, %r8
	addq    %rax, %r8          # r8 = &A[i][0]

	# Zero tmp row i
	movq    96(%rbp), %rax     # nj_aligned4
	shrl    $2, %rax
	movq    %rdx, %rdi
.Lp1_zero_vec:
	test    %rax, %rax
	jz      .Lp1_zero_scalar
	vpxor   %ymm0, %ymm0, %ymm0
	vmovupd %ymm0, (%rdi)
	addq    $32, %rdi
	decq    %rax
	jmp     .Lp1_zero_vec
.Lp1_zero_scalar:
	movq    %r13, %rax
	movq    96(%rbp), %rbp
	subq    %rbp, %rax
.Lp1_zero_scalar_loop:
	test    %rax, %rax
	jz      .Lp1_k_loop
	movq    $0, (%rdi)
	addq    $8, %rdi
	decq    %rax
	jmp     .Lp1_zero_scalar_loop

.Lp1_k_loop:
	# Reset tmp row pointer
	movq    80(%rbp), %rdi
	movq    %r13, %rax
	imulq   %rcx, %rax
	shlq    $3, %rax
	addq    %rax, %rdi

	xorl    %esi, %esi         # k = 0
.Lp1_k:
	cmpl    %r14d, %esi
	jge     .Lp1_next_i

	# s = alpha * A[i][k]
	leaq    (%r8, %rsi, 8), %rax
	movsd   (%rax), %xmm0
	vbroadcastsd %xmm0, %ymm0
	vmulsd  %ymm2, %ymm0, %ymm0
	vbroadcastsd %xmm0, %ymm0

	# B row k: B + k * nj * 8
	movq    %r13, %rax
	imulq   %rsi, %rax
	shlq    $3, %rax
	addq    %r10, %rax
	movq    %rax, %rcx         # rcx = B row pointer

	# Vector part
	movq    96(%rbp), %rax
	shrl    $2, %rax
	movq    %rax, %r8
.Lp1_vec:
	test    %r8, %r8
	jz      .Lp1_scalar
	vmovupd (%rdi), %ymm4
	vmovupd (%rcx), %ymm5
	vmulpd  %ymm0, %ymm5, %ymm5
	vaddpd  %ymm4, %ymm5, %ymm5
	vmovupd %ymm5, (%rdi)
	addq    $32, %rdi
	addq    $32, %rcx
	decq    %r8
	jmp     .Lp1_vec
.Lp1_scalar:
	movq    %r13, %rax
	movq    96(%rbp), %rbp
	subq    %rbp, %rax
.Lp1_scalar_loop:
	test    %rax, %rax
	jz      .Lp1_k_next
	movupd  (%rdi), %xmm4
	movupd  (%rcx), %xmm5
	vmulpd  %ymm0, %xmm5, %xmm5
	vaddpd  %xmm4, %xmm5, %xmm5
	movupd  %xmm5, (%rdi)
	addq    $16, %rdi
	addq    $16, %rcx
	decq    %rax
	jmp     .Lp1_scalar_loop
.Lp1_k_next:
	incq    %rsi
	jmp     .Lp1_k

.Lp1_next_i:
	incq    %rcx
	jmp     .Lp1_i

.Lp1_done:
	# ===== Phase 2: D = beta * D + tmp * C =====
	xorl    %ecx, %ecx         # i = 0
.Lp2_i:
	cmpl    %ebx, %ecx
	jge     .Lp2_done

	# Compute pointers
	movq    %r15, %rax         # nl
	imulq   %rcx, %rax
	shlq    $3, %rax
	addq    %r12, %rax         # rax = &D[i][0]
	movq    %rax, %rdi

	# Scale D row by beta
	movq    104(%rbp), %rax    # nl_aligned4
	shrl    $2, %rax
.Lp2_scale_vec:
	test    %rax, %rax
	jz      .Lp2_scale_scalar
	vmovupd (%rdi), %ymm4
	vmulpd  %ymm3, %ymm4, %ymm4
	vmovupd %ymm4, (%rdi)
	addq    $32, %rdi
	decq    %rax
	jmp     .Lp2_scale_vec
.Lp2_scale_scalar:
	movq    %r15, %rax
	movq    104(%rbp), %rbp
	subq    %rbp, %rax
.Lp2_scale_scalar_loop:
	test    %rax, %rax
	jz      .Lp2_j_loop
	movupd  (%rdi), %xmm4
	vmulpd  %ymm3, %xmm4, %xmm4
	movupd  %xmm4, (%rdi)
	addq    $16, %rdi
	decq    %rax
	jmp     .Lp2_scale_scalar_loop

.Lp2_j_loop:
	# tmp row i pointer
	movq    80(%rbp), %rax     # tmp
	movq    %r13, %rbx
	imulq   %rcx, %rbx
	shlq    $3, %rbx
	addq    %rax, %rbx         # rbx = &tmp[i][0]
	xorl    %esi, %esi         # j = 0
.Lp2_j:
	cmpl    %r13d, %esi
	jge     .Lp2_next_i

	# broadcast tmp[i][j]
	movsd   8(%rbx,%rsi), %xmm0
	# Wait, this is wrong. tmp[i][j] is at rbx + j*8
	# Let me fix:
	leaq    (%rbx, %rsi, 8), %rax
	movsd   (%rax), %xmm0
	vbroadcastsd %xmm0, %ymm0

	# C row j: C + j * nl * 8
	movq    %r15, %rax
	imulq   %rsi, %rax
	shlq    $3, %rax
	addq    %r11, %rax
	movq    %rax, %rcx

	# Vector part
	movq    104(%rbp), %rax
	shrl    $2, %rax
	movq    %rax, %r8
	leaq    (%r12), %rax
	movq    %r15, %rbx
	imulq   %rcx, %rbx
	shlq    $3, %rbx
	addq    %rax, %rbx         # rbx = &D[i][0]
.Lp2_vec:
	test    %r8, %r8
	jz      .Lp2_scalar
	vmovupd (%rbx), %ymm4
	vmovupd (%rcx), %ymm5
	vmulpd  %ymm0, %ymm5, %ymm5
	vaddpd  %ymm4, %ymm5, %ymm5
	vmovupd %ymm5, (%rbx)
	addq    $32, %rbx
	addq    $32, %rcx
	decq    %r8
	jmp     .Lp2_vec
.Lp2_scalar:
	movq    %r15, %rax
	movq    104(%rbp), %rbp
	subq    %rbp, %rax
.Lp2_scalar_loop:
	test    %rax, %rax
	jz      .Lp2_j_next
	movupd  (%rbx), %xmm4
	movupd  (%rcx), %xmm5
	vmulpd  %ymm0, %xmm5, %xmm5
	vaddpd  %xmm4, %xmm5, %xmm5
	movupd  %xmm5, (%rbx)
	addq    $16, %rbx
	addq    $16, %rcx
	decq    %rax
	jmp     .Lp2_scalar_loop
.Lp2_j_next:
	incq    %rsi
	jmp     .Lp2_j

.Lp2_next_i:
	incq    %rcx
	jmp     .Lp2_i

.Lp2_done:
	vzeroupper
	leave
	ret
