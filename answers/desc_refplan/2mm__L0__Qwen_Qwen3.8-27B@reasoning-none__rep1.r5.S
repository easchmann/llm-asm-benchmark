	.section .text
	.globl mm2
	.type mm2, @function

mm2:
	# Save callee-saved registers
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r10
	pushq %r11

	# rsp now at orig_rsp - 64
	# Stack: 0-8 r10(B), 8-16 r11(C), 16-24 r12(D)
	#         24-32 alpha, 32-40 beta, 40-48 nj4, 48-56 nl4
	# Load B, C, D
	movq 56(%rsp), %r10   # B
	movq 64(%rsp), %r11   # C
	movq 72(%rsp), %r12   # D

	# Save alpha and beta
	movsd %xmm0, 24(%rsp)   # alpha
	movsd %xmm1, 32(%rsp)   # beta

	# Precompute nj4 and nl4
	movq  %rsi, %rax
	andq  $-4, %rax
	movq  %rax, 40(%rsp)    # nj4
	movq  %rcx, %rax
	andq  $-4, %rax
	movq  %rax, 48(%rsp)    # nl4

	# =========================================================
	# Phase 1: tmp = alpha * A * B
	# =========================================================
	xorq  %rbx, %rbx          # i = 0
.Lp1_outer:
	cmpq  %rdi, %rbx
	jge   .Lp1_end

	# tmp row i pointer
	movq  %rsi, %rax
	imulq %rbx, %rax
	shlq  $3, %rax
	leaq  (%r8, %rax), %r13   # r13 = &tmp[i*nj]

	# A row i pointer
	movq  %rdx, %rax
	imulq %rbx, %rax
	shlq  $3, %rax
	leaq  (%r9, %rax), %r14   # r14 = &A[i*nk]

	# Zero out tmp row i
	# Vector part
	movq  40(%rsp), %rax       # nj4
	shrq  $2, %rax             # rax = nj4/4
	movq  %rax, %r15           # iteration count
	vpxorq %ymm0, %ymm0, %ymm0
.Lp1_zero_vec:
	testq %r15, %r15
	jz    .Lp1_zero_tail
	vmovupd %ymm0, (%r13)
	addq  $32, %r13
	decq  %r15
	jnz   .Lp1_zero_vec
.Lp1_zero_tail:
	# Scalar tail
	movq  %rsi, %rax
	movq  40(%rsp), %r15
	subq  %r15, %rax           # rax = nj - nj4
.Lp1_zero_tail_loop:
	testq %rax, %rax
	jz    .Lp1_kbody
	movq  $0, (%r13)
	addq  $8, %r13
	decq  %rax
	jnz   .Lp1_zero_tail_loop

	# k loop
	xorq  %rbp, %rbp           # k = 0
.Lp1_kbody:
	cmpq  %rdx, %rbp
	jge   .Lp1_next_i

	# s = alpha * A[i][k]
	movsd 24(%rsp), %xmm0      # alpha
	movsd (%r14, %rbp, 8), %xmm1  # A[i*nk + k]
	vmulpd %xmm0, %xmm1, %xmm1   # xmm1 = alpha * A[i][k]

	# Broadcast s
	vbroadcastsd %xmm1, %ymm3  # ymm3 = [s, s, s, s]

	# B row k pointer
	movq  %rsi, %rax
	imulq %rbp, %rax
	shlq  $3, %rax
	leaq  (%r10, %rax), %r15   # r15 = &B[k*nj]

	# Recompute tmp row i pointer (it was advanced during zeroing)
	movq  %rsi, %rax
	imulq %rbx, %rax
	shlq  $3, %rax
	leaq  (%r8, %rax), %r13    # r13 = &tmp[i*nj]

	# j loop vector part
	movq  40(%rsp), %rax       # nj4
	shrq  $2, %rax             # rax = nj4/4
	movq  %rax, %r14           # iteration count
.Lp1_jvec:
	testq %r14, %r14
	jz    .Lp1_jtail
	vmovupd (%r13), %ymm2
	vmovupd (%r15), %ymm4
	vmulpd  %ymm3, %ymm4, %ymm4
	vaddpd  %ymm2, %ymm4, %ymm2
	vmovupd %ymm2, (%r13)
	addq  $32, %r13
	addq  $32, %r15
	decq  %r14
	jnz   .Lp1_jvec
.Lp1_jtail:
	# Scalar tail
	movq  %rsi, %rax
	movq  40(%rsp), %r14
	subq  %r14, %rax           # rax = nj - nj4
.Lp1_jtail_loop:
	testq %rax, %rax
	jz    .Lp1_kend
	vmovsd  (%r13), %xmm2
	vmovsd  (%r15), %xmm3
	vmulsd  %xmm1, %xmm3, %xmm3  # s * B[k][j]
	vaddsd  %xmm2, %xmm3, %xmm2
	vmovsd  %xmm2, (%r13)
	addq  $8, %r13
	addq  $8, %r15
	decq  %rax
	jnz   .Lp1_jtail_loop
.Lp1_kend:
	addq  $1, %rbp
	jmp   .Lp1_kbody
.Lp1_next_i:
	addq  $1, %rbx
	jmp   .Lp1_outer
.Lp1_end:

	# =========================================================
	# Phase 2: D = beta * D + tmp * C
	# =========================================================
	xorq  %rbx, %rbx           # i = 0
.Lp2_outer:
	cmpq  %rdi, %rbx
	jge   .Lp2_end

	# tmp row i pointer
	movq  %rsi, %rax
	imulq %rbx, %rax
	shlq  $3, %rax
	leaq  (%r8, %rax), %r13    # r13 = &tmp[i*nj]

	# D row i pointer
	movq  %rcx, %rax
	imulq %rbx, %rax
	shlq  $3, %rax
	leaq  (%r12, %rax), %r14   # r14 = &D[i*nl]

	# Scale D row by beta
	movsd 32(%rsp), %xmm0      # beta

	# Broadcast beta
	vbroadcastsd %xmm0, %ymm3  # ymm3 = [beta, beta, beta, beta]

	# Vector part
	movq  48(%rsp), %rax       # nl4
	shrq  $2, %rax             # rax = nl4/4
	movq  %rax, %r15           # iteration count
.Lp2_scale_vec:
	testq %r15, %r15
	jz    .Lp2_scale_tail
	vmovupd (%r14), %ymm2
	vmulpd  %ymm3, %ymm2, %ymm2
	vmovupd %ymm2, (%r14)
	addq  $32, %r14
	decq  %r15
	jnz   .Lp2_scale_vec
.Lp2_scale_tail:
	# Scalar tail
	movq  %rcx, %rax
	movq  48(%rsp), %r15
	subq  %r15, %rax           # rax = nl - nl4
.Lp2_scale_tail_loop:
	testq %rax, %rax
	jz    .Lp2_jbody
	vmovsd  (%r14), %xmm2
	vmulpd  %xmm0, %xmm2, %xmm2
	vmovsd  %xmm2, (%r14)
	addq  $8, %r14
	decq  %rax
	jnz   .Lp2_scale_tail_loop

	# j loop
	xorq  %rbp, %rbp           # j = 0
.Lp2_jbody:
	cmpq  %rsi, %rbp
	jge   .Lp2_next_i

	# t = tmp[i][j]
	vmovsd (%r13, %rbp, 8), %xmm0  # xmm0 = tmp[i][j]

	# Broadcast t
	vbroadcastsd %xmm0, %ymm3  # ymm3 = [t, t, t, t]

	# C row j pointer
	movq  %rcx, %rax
	imulq %rbp, %rax
	shlq  $3, %rax
	leaq  (%r11, %rax), %r15   # r15 = &C[j*nl]

	# Recompute D row i pointer
	movq  %rcx, %rax
	imulq %rbx, %rax
	shlq  $3, %rax
	leaq  (%r12, %rax), %r14   # r14 = &D[i*nl]

	# l loop vector part
	movq  48(%rsp), %rax       # nl4
	shrq  $2, %rax             # rax = nl4/4
	movq  %rax, %r13           # iteration count (reuse r13, we're done with tmp row base for this j)
.Lp2_lvec:
	testq %r13, %r13
	jz    .Lp2_ltail
	vmovupd (%r14), %ymm2
	vmovupd (%r15), %ymm4
	vmulpd  %ymm3, %ymm4, %ymm4
	vaddpd  %ymm2, %ymm4, %ymm2
	vmovupd %ymm2, (%r14)
	addq  $32, %r14
	addq  $32, %r15
	decq  %r13
	jnz   .Lp2_lvec
.Lp2_ltail:
	# Scalar tail
	movq  %rcx, %rax
	movq  48(%rsp), %r13
	subq  %r13, %rax           # rax = nl - nl4
.Lp2_ltail_loop:
	testq %rax, %rax
	jz    .Lp2_jend
	vmovsd  (%r14), %xmm2
	vmovsd  (%r15), %xmm3
	vmulsd  %xmm0, %xmm3, %xmm3  # t * C[j][l]
	vaddsd  %xmm2, %xmm3, %xmm2
	vmovsd  %xmm2, (%r14)
	addq  $8, %r14
	addq  $8, %r15
	decq  %rax
	jnz   .Lp2_ltail_loop
.Lp2_jend:
	addq  $1, %rbp
	jmp   .Lp2_jbody
.Lp2_next_i:
	addq  $1, %rbx
	jmp   .Lp2_outer
.Lp2_end:

	# Epilogue
	popq  %r11
	popq  %r10
	popq  %r15
	popq  %r14
	popq  %r13
	popq  %r12
	popq  %rbp
	popq  %rbx
	vzeroupper
	ret

	.size mm2, .-mm2
