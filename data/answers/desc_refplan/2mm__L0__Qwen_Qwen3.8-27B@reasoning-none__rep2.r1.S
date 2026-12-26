	.text
	.globl mm2
	.type mm2, @function

mm2:
	# System V x86-64 calling convention:
	# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A
	# [rsp+8]=B, [rsp+16]=C, [rsp+24]=D
	# xmm0=alpha, xmm1=beta

	# Save callee-saved registers
	pushq   %rbx
	pushq   %rbp
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	# 6 pushes = 48 bytes
	# B is at original rsp+8, now at rsp+48+8 = rsp+56
	# C is at rsp+64, D at rsp+72

	movq    56(%rsp), %r10   # r10 = B
	movq    64(%rsp), %r11   # r11 = C
	movq    72(%rsp), %r12   # r12 = D

	# Save A pointer since r9 will be reused
	movq    %r9, %r15        # r15 = A (temporarily, we'll manage it)
	# Actually let me use a cleaner approach. Let me just keep r9=A and use other registers.
	# On entry r9=A, we need to keep it. Let me not overwrite r9.

	# Broadcast beta for use in phase 2
	vbroadcastsd %xmm1, %ymm3

	# ============ Phase 1: tmp = alpha * A * B ============
	# For each i in 0..ni-1:
	#   Zero tmp row i (nj elements)
	#   For k in 0..nk-1:
	#     s = alpha * A[i][k]
	#     For j in 0..nj-1:
	#       tmp[i][j] += s * B[k][j]

	xorq    %rbx, %rbx       # i = 0
	cmpq    %rdi, %rbx       # i < ni?
	jge     .Lphase2_start

.Lp1_i:
	# tmp_row = tmp + i * nj * 8
	# A_row   = A   + i * nk * 8

	# r13 = tmp + i*nj*8
	movq    %rbx, %r13
	imulq   %rsi, %r13
	salq    $3, %r13
	addq    %r8, %r13

	# r14 = A + i*nk*8
	movq    %rbx, %r14
	imulq   %rdx, %r14
	salq    $3, %r14
	addq    %r9, %r14

	# --- Zero tmp row i ---
	movq    %rsi, %r9        # r9 = nj
	andq    $-4, %r9         # r9 = nj & ~3
	xorq    %rax, %rax       # j = 0
	vxorps  %ymm5, %ymm5
	cmpq    $0, %r9
	jle     .Lp1_zero_scalar

.Lp1_zero_vec:
	vmovups %ymm5, 0(%r13,%rax,8)
	addq    $4, %rax
	cmpq    %r9, %rax
	jl      .Lp1_zero_vec
.Lp1_zero_scalar:
	cmpq    %rsi, %rax       # rax = nj&~3, compare with nj
	jge     .Lp1_zero_done
.Lp1_zero_scalar_loop:
	movsd   %xmm5, 0(%r13,%rax,8)
	addq    $1, %rax
	cmpq    %rsi, %rax
	jl      .Lp1_zero_scalar_loop
.Lp1_zero_done:

	# --- k loop ---
	xorq    %rbp, %rbp       # k = 0
	cmpq    %rdx, %rbp       # k < nk?
	jge     .Lp1_next_i

.Lp1_k:
	# s = alpha * A_row[k]
	movsd   0(%r14,%rbp,8), %xmm4
	vmulsd  %xmm0, %xmm4, %xmm4

	# B_row = B + k * nj * 8
	movq    %rbp, %r15
	imulq   %rsi, %r15
	salq    $3, %r15
	addq    %r10, %r15

	# Vector part: j = 0..(nj&~3)-1 step 4
	movq    %rsi, %r9
	andq    $-4, %r9
	xorq    %rax, %rax
	cmpq    $0, %r9
	jle     .Lp1_k_scalar

	vbroadcastsd %xmm4, %ymm2

.Lp1_k_vec:
	vmulps  0(%r15,%rax,8), %ymm2, %ymm2
	vaddps  0(%r13,%rax,8), %ymm2, %ymm2
	vmovups %ymm2, 0(%r13,%rax,8)
	addq    $4, %rax
	cmpq    %r9, %rax
	jl      .Lp1_k_vec
.Lp1_k_scalar:
	cmpq    %rsi, %rax
	jge     .Lp1_k_next
.Lp1_k_scalar_loop:
	movsd   0(%r15,%rax,8), %xmm2
	vmulsd  %xmm4, %xmm2, %xmm2
	vaddsd  0(%r13,%rax,8), %xmm2, %xmm2
	movsd   %xmm2, 0(%r13,%rax,8)
	addq    $1, %rax
	cmpq    %rsi, %rax
	jl      .Lp1_k_scalar_loop
.Lp1_k_next:
	addq    $1, %rbp
	cmpq    %rdx, %rbp
	jl      .Lp1_k

.Lp1_next_i:
	addq    $1, %rbx
	cmpq    %rdi, %rbx
	jl      .Lp1_i

	# ============ Phase 2: D = beta * D + tmp * C ============
	# For each i in 0..ni-1:
	#   Scale D row i by beta
	#   For j in 0..nj-1:
	#     t = tmp[i][j]
	#     For l in 0..nl-1:
	#       D[i][l] += t * C[j][l]

.Lphase2_start:
	xorq    %rbx, %rbx
	cmpq    %rdi, %rbx
	jge     .Ldone

.Lp2_i:
	# D_row   = D   + i * nl * 8
	# tmp_row = tmp + i * nj * 8

	# r14 = D + i*nl*8
	movq    %rbx, %r14
	imulq   %rcx, %r14
	salq    $3, %r14
	addq    %r12, %r14

	# r13 = tmp + i*nj*8
	movq    %rbx, %r13
	imulq   %rsi, %r13
	salq    $3, %r13
	addq    %r8, %r13

	# --- Scale D row by beta ---
	movq    %rcx, %r9        # r9 = nl
	andq    $-4, %r9         # r9 = nl & ~3
	xorq    %rax, %rax
	cmpq    $0, %r9
	jle     .Lp2_scale_scalar

.Lp2_scale_vec:
	vmulps  0(%r14,%rax,8), %ymm3, %ymm4
	vmovups %ymm4, 0(%r14,%rax,8)
	addq    $4, %rax
	cmpq    %r9, %rax
	jl      .Lp2_scale_vec
.Lp2_scale_scalar:
	cmpq    %rcx, %rax
	jge     .Lp2_scale_done
.Lp2_scale_scalar_loop:
	vmulsd  0(%r14,%rax,8), %xmm1, %xmm4
	movsd   %xmm4, 0(%r14,%rax,8)
	addq    $1, %rax
	cmpq    %rcx, %rax
	jl      .Lp2_scale_scalar_loop
.Lp2_scale_done:

	# --- j loop ---
	xorq    %rbp, %rbp
	cmpq    %rsi, %rbp
	jge     .Lp2_next_i

.Lp2_j:
	# t = tmp_row[j]
	movsd   0(%r13,%rbp,8), %xmm4

	# C_row = C + j * nl * 8
	movq    %rbp, %r15
	imulq   %rcx, %r15
	salq    $3, %r15
	addq    %r11, %r15

	# Vector part: l = 0..(nl&~3)-1 step 4
	movq    %rcx, %r9
	andq    $-4, %r9
	xorq    %rax, %rax
	cmpq    $0, %r9
	jle     .Lp2_j_scalar

	vbroadcastsd %xmm4, %ymm2

.Lp2_j_vec:
	vmulps  0(%r15,%rax,8), %ymm2, %ymm2
	vaddps  0(%r14,%rax,8), %ymm2, %ymm2
	vmovups %ymm2, 0(%r14,%rax,8)
	addq    $4, %rax
	cmpq    %r9, %rax
	jl      .Lp2_j_vec
.Lp2_j_scalar:
	cmpq    %rcx, %rax
	jge     .Lp2_j_next
.Lp2_j_scalar_loop:
	movsd   0(%r15,%rax,8), %xmm2
	vmulsd  %xmm4, %xmm2, %xmm2
	vaddsd  0(%r14,%rax,8), %xmm2, %xmm2
	movsd   %xmm2, 0(%r14,%rax,8)
	addq    $1, %rax
	cmpq    %rcx, %rax
	jl      .Lp2_j_scalar_loop
.Lp2_j_next:
	addq    $1, %rbp
	cmpq    %rsi, %rbp
	jl      .Lp2_j

.Lp2_next_i:
	addq    $1, %rbx
	cmpq    %rdi, %rbx
	jl      .Lp2_i

.Ldone:
	vzeroupper
	popa
	movq    %rax, %r15
	popa
	movq    %rax, %r14
	popa
	movq    %rax, %r13
	popa
	movq    %rax, %r12
	popa
	movq    %rax, %rbp
	popa
	movq    %rax, %rbx
	ret

	.size mm2, .-mm2
