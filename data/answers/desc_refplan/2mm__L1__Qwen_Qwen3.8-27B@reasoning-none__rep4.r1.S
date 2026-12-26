	.text
	.globl mm2
	.type mm2, @function

mm2:
	pushq   %rbp
	pushq   %r15
	pushq   %r14
	pushq   %r13
	pushq   %r12
	pushq   %r11
	pushq   %r10
	pushq   %rbx

	# After 8 pushes, rsp has moved down by 64
	# Original stack layout:
	# [rsp]     = saved rbp
	# [rsp+8]   = saved r15
	# [rsp+16]  = saved r14
	# [rsp+24]  = saved r13
	# [rsp+32]  = saved r12
	# [rsp+40]  = saved r11
	# [rsp+48]  = saved r10
	# [rsp+56]  = B (7th arg)
	# [rsp+64]  = C (8th arg)
	# [rsp+72]  = D (9th arg)
	movq    56(%rsp), %r10    # B
	movq    64(%rsp), %r11    # C
	movq    72(%rsp), %r12    # D

	# At this point:
	# rdi = ni, rsi = nj, rdx = nk, rcx = nl
	# r8 = tmp, r9 = A
	# xmm0 = alpha, xmm1 = beta
	# r10 = B, r11 = C, r12 = D

	# Save alpha and beta on stack for later use
	vmovsd  %xmm0, 80(%rsp)
	vmovsd  %xmm1, 88(%rsp)

	# ==================== Phase 1: tmp = alpha * A * B ====================
	# tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]

	# i loop counter
	movq    $0, %rbx          # i = 0

i_loop_1:
	# Check if i < ni
	cmpq    %rdi, %rbx
	jge     end_phase1

	# Compute row i pointers
	# tmp row i is at tmp + i * nj * 8
	lea     (%r8, %rbx, 8), %r13  # This is wrong, need to multiply by nj first
	# Actually: tmp[i][0] = tmp + i * nj * 8
	# Let me compute properly:
	movq    %rsi, %rax
	imulq   %rbx, %rax        # rax = i * nj
	salq    $3, %rax          # rax = i * nj * 8
	lea     (%r8, %rax), %r13  # r13 = &tmp[i][0]

	# A row i is at A + i * nk * 8
	movq    %rdx, %rax
	imulq   %rbx, %rax        # rax = i * nk
	salq    $3, %rax          # rax = i * nk * 8
	lea     (%r9, %rax), %r14  # r14 = &A[i][0]

	# Zero out tmp row i (nj doubles)
	movq    %rsi, %rax        # rax = nj (count of doubles)
	jz      k_loop_1

	# Zero vector part
	movq    %rsi, %r9
	andq    $-4, %r9          # r9 = nj & ~3
	jz      zero_scalar_1
	zero_vec_1:
	cmpq    $4, %r9
	jl      zero_scalar_1
	vpxor   %ymm0, %ymm0
	vmovups %ymm0, (%r13)
	addq    $32, %r13
	subq    $4, %r9
	cmpq    $4, %r9
	jge     zero_vec_1

	# Zero scalar tail
	zero_scalar_1:
	testq   %r9, %r9
	jz      k_loop_1
	vpxor   %xmm0, %xmm0
	vmovsd  %xmm0, (%r13)
	addq    $8, %r13
	decq    %r9
	jnz     zero_scalar_1

	# k loop: k = 0..nk-1
	movq    $0, %rbp          # k = 0
k_loop_1:
	# Check if k < nk
	cmpq    %rdx, %rbp
	jge     next_i_1

	# s = alpha * A[i][k]
	# A[i][k] is at A + (i*nk + k) * 8 = r14 + k*8
	lea     (%r14, %rbp, 8), %rax
	vmovsd  (%rax), %xmm2     # xmm2 = A[i][k]
	vmulsd  80(%rsp), %xmm2   # xmm2 = alpha * A[i][k] = s

	# B row k is at B + k * nj * 8
	movq    %rsi, %rax
	imulq   %rbp, %rax        # rax = k * nj
	salq    $3, %rax          # rax = k * nj * 8
	lea     (%r10, %rax), %r15  # r15 = &B[k][0]

	# j loop: j = 0..nj-1
	# tmp[i][j] += s * B[k][j]
	movq    %rsi, %rax        # rax = nj
	jz      next_k_1

	# Vector part
	movq    %rsi, %r9
	andq    $-4, %r9          # r9 = nj & ~3
	jz      j_scalar_1

	# Broadcast s to ymm
	vbroadcastsd %xmm2, %ymm2
	j_vec_1:
	cmpq    $4, %r9
	jl      j_scalar_1
	vmovups (%r15), %ymm3
	vmulpd  %ymm2, %ymm3
	vmovups (%r13), %ymm4
	vaddpd  %ymm3, %ymm4
	vmovups %ymm4, (%r13)
	addq    $32, %r13
	addq    $32, %r15
	subq    $4, %r9
	cmpq    $4, %r9
	jge     j_vec_1

	# Scalar tail
	j_scalar_1:
	testq   %r9, %r9
	jz      next_k_1
	vbroadcastsd %xmm2, %xmm2
	j_scalar_loop_1:
	vmulsd  (%r15), %xmm3
	vaddsd  (%r13), %xmm3
	vmovsd  %xmm3, (%r13)
	addq    $8, %r13
	addq    $8, %r15
	decq    %r9
	jnz     j_scalar_loop_1

next_k_1:
	incq    %rbp
	jmp     k_loop_1

next_i_1:
	incq    %rbx
	jmp     i_loop_1
end_phase1:

	# ==================== Phase 2: D = beta * D + tmp * C ====================
	# D[i][l] = beta * D[i][l] + sum_j tmp[i][j] * C[j][l]

	# First, scale D rows by beta
	movq    $0, %rbx          # i = 0
i_scale_loop:
	# Check if i < ni
	cmpq    %rdi, %rbx
	jge     end_scale

	# D row i is at D + i * nl * 8
	movq    %rcx, %rax
	imulq   %rbx, %rax        # rax = i * nl
	salq    $3, %rax          # rax = i * nl * 8
	lea     (%r12, %rax), %r13  # r13 = &D[i][0]

	# Scale nl elements by beta
	movq    %rcx, %rax        # rax = nl
	jz      next_i_scale

	# Vector part
	movq    %rcx, %r9
	andq    $-4, %r9          # r9 = nl & ~3
	jz      scale_scalar
	vbroadcastsd 88(%rsp), %ymm0
	scale_vec:
	cmpq    $4, %r9
	jl      scale_scalar
	vmovups (%r13), %ymm1
	vmulpd  %ymm0, %ymm1
	vmovups %ymm1, (%r13)
	addq    $32, %r13
	subq    $4, %r9
	cmpq    $4, %r9
	jge     scale_vec

	# Scalar tail
	scale_scalar:
	testq   %r9, %r9
	jz      next_i_scale
	vbroadcastsd 88(%rsp), %xmm0
	scale_scalar_loop:
	vmovsd  (%r13), %xmm1
	vmulpd  %xmm0, %xmm1
	vmovsd  %xmm1, (%r13)
	addq    $8, %r13
	decq    %r9
	jnz     scale_scalar_loop

next_i_scale:
	incq    %rbx
	jmp     i_scale_loop
end_scale:

	# Now D = beta * D + tmp * C
	# For each i, j, l:
	#   D[i][l] += tmp[i][j] * C[j][l]
	movq    $0, %rbx          # i = 0
i_loop_2:
	# Check if i < ni
	cmpq    %rdi, %rbx
	jge     done

	# tmp row i is at tmp + i * nj * 8
	movq    %rsi, %rax
	imulq   %rbx, %rax        # rax = i * nj
	salq    $3, %rax          # rax = i * nj * 8
	lea     (%r8, %rax), %r13  # r13 = &tmp[i][0]

	# D row i is at D + i * nl * 8
	movq    %rcx, %rax
	imulq   %rbx, %rax        # rax = i * nl
	salq    $3, %rax          # rax = i * nl * 8
	lea     (%r12, %rax), %r14  # r14 = &D[i][0]

	# j loop: j = 0..nj-1
	movq    $0, %rbp          # j = 0
j_loop_2:
	# Check if j < nj
	cmpq    %rsi, %rbp
	jge     next_i_2

	# tmp[i][j]
	lea     (%r13, %rbp, 8), %rax
	vmovsd  (%rax), %xmm2     # xmm2 = tmp[i][j]

	# C row j is at C + j * nl * 8
	movq    %rcx, %rax
	imulq   %rbp, %rax        # rax = j * nl
	salq    $3, %rax          # rax = j * nl * 8
	lea     (%r11, %rax), %r15  # r15 = &C[j][0]

	# l loop: l = 0..nl-1
	# D[i][l] += tmp[i][j] * C[j][l]
	movq    %rcx, %rax        # rax = nl
	jz      next_j_2

	# Vector part
	movq    %rcx, %r9
	andq    $-4, %r9          # r9 = nl & ~3
	jz      l_scalar

	# Broadcast tmp[i][j] to ymm
	vbroadcastsd %xmm2, %ymm2
	l_vec:
	cmpq    $4, %r9
	jl      l_scalar
	vmovups (%r15), %ymm3
	vmulpd  %ymm2, %ymm3
	vmovups (%r14), %ymm4
	vaddpd  %ymm3, %ymm4
	vmovups %ymm4, (%r14)
	addq    $32, %r14
	addq    $32, %r15
	subq    $4, %r9
	cmpq    $4, %r9
	jge     l_vec

	# Scalar tail
	l_scalar:
	testq   %r9, %r9
	jz      next_j_2
	l_scalar_loop:
	vmulsd  (%r15), %xmm3
	vaddsd  (%r14), %xmm3
	vmovsd  %xmm3, (%r14)
	addq    $8, %r14
	addq    $8, %r15
	decq    %r9
	jnz     l_scalar_loop

next_j_2:
	incq    %rbp
	jmp     j_loop_2

next_i_2:
	incq    %rbx
	jmp     i_loop_2

done:
	# Restore registers and return
	popq    %rbx
	popq    %r10
	popq    %r11
	popq    %r12
	popq    %r13
	popq    %r14
	popq    %r15
	popq    %rbp
	vzeroupper
	ret

	.size mm2, .-mm2
