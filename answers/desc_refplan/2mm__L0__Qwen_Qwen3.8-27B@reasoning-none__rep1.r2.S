	.section .text
	.globl mm2
	.type mm2, @function

mm2:
	# Arguments (System V):
	#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
	#   r8  = tmp, r9 = A
	#   [orig_rsp+8]  = B
	#   [orig_rsp+16] = C
	#   [orig_rsp+24] = D
	#   xmm0 = alpha, xmm1 = beta

	# Save callee-saved registers
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r10
	pushq %r11

	# After 8 pushes, rsp = orig_rsp - 64
	# B at orig_rsp+8  => rsp + 72
	# C at orig_rsp+16 => rsp + 80
	# D at orig_rsp+24 => rsp + 88

	# Load B, C, D into callee-saved registers
	movq  72(%rsp), %r10   # r10 = B
	movq  80(%rsp), %r11   # r11 = C
	movq  88(%rsp), %r12   # r12 = D

	# Save alpha and beta on stack
	movsd %xmm0, 48(%rsp)   # save alpha
	movsd %xmm1, 56(%rsp)   # save beta

	# Precompute nj & -4 and nl & -4
	movq  %rsi, %rax
	andq  $-4, %rax
	movq  %rax, 32(%rsp)     # nj4
	movq  %rcx, %rax
	andq  $-4, %rax
	movq  %rax, 40(%rsp)     # nl4

	# =========================================================
	# Phase 1: tmp = alpha * A * B
	# =========================================================
	xorq  %rbx, %rbx          # i = 0
.Lp1_outer:
	cmpq  %rdi, %rbx
	jge   .Lp1_end

	# Compute pointers for row i
	# tmp row i: r8 + i * nj * 8
	movq  %rsi, %rax
	imulq %rbx, %rax
	shlq  $3, %rax
	leaq  (%r8, %rax), %r14    # r14 = &tmp[i*nj]

	# A row i: r9 + i * nk * 8
	movq  %rdx, %rax
	imulq %rbx, %rax
	shlq  $3, %rax
	leaq  (%r9, %rax), %r15    # r15 = &A[i*nk]

	# Zero out tmp row i
	# Vector part: nj4/4 iterations
	movq  32(%rsp), %rax       # nj4
	shrq  $2, %rax             # rax = nj4/4
	movq  %rax, %r13           # r13 = iteration count for vector
	vpxorq %ymm0, %ymm0, %ymm0 # ymm0 = 0 (for zeroing)
.Lp1_zero_vec:
	testq %r13, %r13
	jz    .Lp1_zero_tail
	vmovupd %ymm0, (%r14)
	addq  $32, %r14
	decq  %r13
	jnz   .Lp1_zero_vec
.Lp1_zero_tail:
	# Scalar tail: nj - nj4 elements
	movq  %rsi, %rax
	movq  32(%rsp), %r13
	subq  %r13, %rax           # rax = nj - nj4
.Lp1_zero_tail_loop:
	testq %rax, %rax
	jz    .Lp1_kloop
	movq  $0, (%r14)
	addq  $8, %r14
	decq  %rax
	jnz   .Lp1_zero_tail_loop

	# k loop
	xorq  %rbp, %rbp           # k = 0
.Lp1_kbody:
	cmpq  %rdx, %rbp           # k < nk?
	jge   .Lp1_next_i

	# s = alpha * A[i][k]
	movsd 48(%rsp), %xmm0      # alpha
	movsd (%r15, %rbp, 8), %xmm1  # A[i*nk + k]
	vmulpd %xmm0, %xmm1, %xmm1   # xmm1 = alpha * A[i][k]

	# Broadcast s to all 4 lanes using shuffle
	movhlps %xmm1, %xmm2       # swap: xmm2 = [s, s]
	movlpd  %xmm1, %xmm2       # xmm2 = [s, s]
	vpermilpd $0x00, %xmm2, %ymm3  # broadcast s to all 4 lanes

	# B row k: r10 + k * nj * 8
	movq  %rsi, %rax
	imulq %rbp, %rax
	shlq  $3, %rax
	leaq  (%r10, %rax), %r13   # r13 = &B[k*nj]

	# Recompute tmp row i pointer (r14 was advanced during zeroing)
	movq  %rsi, %rax
	imulq %rbx, %rax
	shlq  $3, %rax
	leaq  (%r8, %rax), %r14    # r14 = &tmp[i*nj]

	# j loop vector part: nj4/4 iterations
	movq  32(%rsp), %rax       # nj4
	shrq  $2, %rax             # rax = nj4/4
	movq  %rax, %r15           # r15 = iteration count
.Lp1_jvec:
	testq %r15, %r15
	jz    .Lp1_jtail
	vmovupd (%r14), %ymm2
	vmovupd (%r13), %ymm4
	vmulpd  %ymm3, %ymm4, %ymm4
	vaddpd  %ymm2, %ymm4, %ymm2
	vmovupd %ymm2, (%r14)
	addq  $32, %r14
	addq  $32, %r13
	decq  %r15
	jnz   .Lp1_jvec
.Lp1_jtail:
	# Scalar tail: nj - nj4 elements
	movq  %rsi, %rax
	movq  32(%rsp), %r13
	subq  %r13, %rax           # rax = nj - nj4
.Lp1_jtail_loop:
	testq %rax, %rax
	jz    .Lp1_kend
	vmovsd  (%r14), %xmm2
	vmovsd  (%r13), %xmm3
	vmulsd  %xmm1, %xmm3, %xmm3  # s * B[k][j]
	vaddsd  %xmm2, %xmm3, %xmm2
	vmovsd  %xmm2, (%r14)
	addq  $8, %r14
	addq  $8, %r13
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

	# tmp row i: r8 + i * nj * 8
	movq  %rsi, %rax
	imulq %rbx, %rax
	shlq  $3, %rax
	leaq  (%r8, %rax), %r14    # r14 = &tmp[i*nj]

	# D row i: r12 + i * nl * 8
	movq  %rcx, %rax
	imulq %rbx, %rax
	shlq  $3, %rax
	leaq  (%r12, %rax), %r15   # r15 = &D[i*nl]

	# Scale D row by beta
	movsd 56(%rsp), %xmm0      # beta

	# Broadcast beta to all 4 lanes
	movhlps %xmm0, %xmm2       # swap: xmm2 = [beta, beta]
	movlpd  %xmm0, %xmm2       # xmm2 = [beta, beta]
	vpermilpd $0x00, %xmm2, %ymm3  # ymm3 = beta broadcast

	# Vector part: nl4/4 iterations
	movq  40(%rsp), %rax       # nl4
	shrq  $2, %rax             # rax = nl4/4
	movq  %rax, %r13           # r13 = iteration count
.Lp2_scale_vec:
	testq %r13, %r13
	jz    .Lp2_scale_tail
	vmovupd (%r15), %ymm2
	vmulpd  %ymm3, %ymm2, %ymm2
	vmovupd %ymm2, (%r15)
	addq  $32, %r15
	decq  %r13
	jnz   .Lp2_scale_vec
.Lp2_scale_tail:
	# Scalar tail: nl - nl4 elements
	movq  %rcx, %rax
	movq  40(%rsp), %r13
	subq  %r13, %rax           # rax = nl - nl4
.Lp2_scale_tail_loop:
	testq %rax, %rax
	jz    .Lp2_jloop
	vmovsd  (%r15), %xmm2
	vmulpd  %xmm0, %xmm2, %xmm2
	vmovsd  %xmm2, (%r15)
	addq  $8, %r15
	decq  %rax
	jnz   .Lp2_scale_tail_loop

	# j loop: for j in 0..nj-1
	xorq  %rbp, %rbp           # j = 0
.Lp2_jbody:
	cmpq  %rsi, %rbp           # j < nj?
	jge   .Lp2_next_i

	# t = tmp[i][j]
	vmovsd (%r14, %rbp, 8), %xmm0  # xmm0 = tmp[i][j]

	# Broadcast t to all 4 lanes
	movhlps %xmm0, %xmm2       # swap: xmm2 = [t, t]
	movlpd  %xmm0, %xmm2       # xmm2 = [t, t]
	vpermilpd $0x00, %xmm2, %ymm3  # ymm3 = t broadcast

	# C row j: r11 + j * nl * 8
	movq  %rcx, %rax
	imulq %rbp, %rax
	shlq  $3, %rax
	leaq  (%r11, %rax), %r13   # r13 = &C[j*nl]

	# Recompute D row i pointer
	movq  %rcx, %rax
	imulq %rbx, %rax
	shlq  $3, %rax
	leaq  (%r12, %rax), %r15   # r15 = &D[i*nl]

	# l loop vector part: nl4/4 iterations
	movq  40(%rsp), %rax       # nl4
	shrq  $2, %rax             # rax = nl4/4
	movq  %rax, %r14           # r14 = iteration count (reuse)
.Lp2_lvec:
	testq %r14, %r14
	jz    .Lp2_ltail
	vmovupd (%r15), %ymm2
	vmovupd (%r13), %ymm4
	vmulpd  %ymm3, %ymm4, %ymm4
	vaddpd  %ymm2, %ymm4, %ymm2
	vmovupd %ymm2, (%r15)
	addq  $32, %r15
	addq  $32, %r13
	decq  %r14
	jnz   .Lp2_lvec
.Lp2_ltail:
	# Scalar tail: nl - nl4 elements
	movq  %rcx, %rax
	movq  40(%rsp), %r13
	subq  %r13, %rax           # rax = nl - nl4
.Lp2_ltail_loop:
	testq %rax, %rax
	jz    .Lp2_jend
	vmovsd  (%r15), %xmm2
	vmovsd  (%r13), %xmm3
	vmulsd  %xmm0, %xmm3, %xmm3  # t * C[j][l]
	vaddsd  %xmm2, %xmm3, %xmm2
	vmovsd  %xmm2, (%r15)
	addq  $8, %r15
	addq  $8, %r13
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
