	.text
	.globl mm3
	.type mm3, @function

mm3:
	pushq   %rbx
	pushq   %rbp
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	# After 6 pushes (48 bytes), the 7th through 12th args are at:
	# rsp+48=A, rsp+56=B, rsp+64=F, rsp+72=C, rsp+80=D, rsp+88=G
	# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E

	# ================================================================
	# GEMM 1: E = A * B
	# E(ni x nj), A(ni x nk), B(nk x nj)
	# p=ni, q=nj, r=nk
	# ================================================================
	movq    %rsi, %rax
	shrq    $2, %rax
	movq    %rax, %r10        # r10 = q/4 = nj/4
	movq    %rsi, %rax
	andq    $3, %rax
	movq    %rax, %r11        # r11 = q%4 = nj%4

	movq    48(%rsp), %r12    # r12 = A base
	movq    56(%rsp), %r13    # r13 = B base

	movq    $0, %rbx          # i = 0

.L1i:
	# &A[i*nk]
	movq    %rdx, %rax
	imulq   %rbx, %rax
	leaq    (%r12,%rax,8), %r12   # r12 = &A[i*nk]
	# &E[i*nj]
	movq    %rsi, %rax
	imulq   %rbx, %rax
	leaq    (%r9,%rax,8), %r14    # r14 = &E[i*nj]

	# Zero E row
	movq    %r10, %rax
	vpxor   %xmm1, %xmm1
	vbroadcastss %xmm1, %ymm1
.L1zv:
	vmovups %ymm1, (%r14)
	addq    $32, %r14
	decq    %rax
	jnz     .L1zv
	movq    %r11, %rax
.L1zs:
	vmovsd  %xmm1, (%r14)
	addq    $8, %r14
	decq    %rax
	jnz     .L1zs

	movq    $0, %rbp          # k = 0

.L1k:
	# &B[k*nj]
	movq    %rsi, %rax
	imulq   %rbp, %rax
	leaq    (%r13,%rax,8), %r15   # r15 = &B[k*nj]
	# A[i*nk+k]
	leaq    (%r12,%rbp,8), %rax
	vmovsd  (%rax), %ymm0

	# &E[i*nj]
	movq    %rsi, %rax
	imulq   %rbx, %rax
	leaq    (%r9,%rax,8), %r14

	movq    %r10, %rax
.L1v:
	vmovups 0(,%r15,8), %ymm1
	vmulps  %ymm0, %ymm1, %ymm2
	vaddps  (%r14), %ymm2, %ymm2
	vmovups %ymm2, (%r14)
	addq    $32, %r14
	addq    $32, %r15
	decq    %rax
	jnz     .L1v
	movq    %r11, %rax
.L1s:
	vmovsd  0(,%r15,8), %xmm1
	vmulsd  %ymm0, %xmm1, %xmm2
	vaddsd  (%r14), %xmm2, %xmm2
	vmovsd  %xmm2, (%r14)
	addq    $8, %r14
	addq    $8, %r15
	decq    %rax
	jnz     .L1s

	incq    %rbp
	cmpq    %rdx, %rbp
	jl      .L1k

	incq    %rbx
	cmpq    %rdi, %rbx
	jl      .L1i

	# ================================================================
	# GEMM 2: F = C * D
	# F(nj x nl), C(nj x nm), D(nm x nl)
	# p=nj, q=nl, r=nm
	# ================================================================
	movq    %rcx, %rax
	shrq    $2, %rax
	movq    %rax, %r10        # r10 = nl/4
	movq    %rcx, %rax
	andq    $3, %rax
	movq    %rax, %r11        # r11 = nl%4

	movq    64(%rsp), %r12    # r12 = F base
	movq    72(%rsp), %r13    # r13 = C base
	movq    80(%rsp), %r14    # r14 = D base

	movq    $0, %rbx

.L2i:
	# &C[i*nm]
	movq    %r8, %rax
	imulq   %rbx, %rax
	leaq    (%r13,%rax,8), %r13   # r13 = &C[i*nm]
	# &F[i*nl]
	movq    %rcx, %rax
	imulq   %rbx, %rax
	leaq    (%r12,%rax,8), %r15   # r15 = &F[i*nl]

	# Zero F row
	movq    %r10, %rax
	vpxor   %xmm1, %xmm1
	vbroadcastss %xmm1, %ymm1
.L2zv:
	vmovups %ymm1, (%r15)
	addq    $32, %r15
	decq    %rax
	jnz     .L2zv
	movq    %r11, %rax
.L2zs:
	vmovsd  %xmm1, (%r15)
	addq    $8, %r15
	decq    %rax
	jnz     .L2zs

	movq    $0, %rbp

.L2k:
	# &D[k*nl]
	movq    %rcx, %rax
	imulq   %rbp, %rax
	leaq    (%r14,%rax,8), %rax   # rax = &D[k*nl]
	movq    %rax, %r15            # r15 = &D[k*nl]
	# C_val = C[i*nm+k]
	leaq    (%r13,%rbp,8), %rax   # rax = &C[i*nm+k]
	vmovsd  (%rax), %ymm0
	# X_row = &F[i*nl]
	movq    %rcx, %rax
	imulq   %rbx, %rax
	leaq    (%r12,%rax,8), %rax   # rax = &F[i*nl]
	movq    %rax, %r13            # r13 = &F[i*nl] (temporarily, but r13 is C row... let me use a different approach)
	# Actually, r13 is &C[i*nm]. I need to keep that. Let me use a different register for F row.
	# Let me reload F row pointer each iteration.

	# F_row = &F[i*nl]
	movq    %rcx, %rax
	imulq   %rbx, %rax
	leaq    (%r12,%rax,8), %r13   # r13 = &F[i*nl] (overwriting C row, but we already loaded C_val)

	movq    %r10, %rax
.L2v:
	vmovups 0(,%r15,8), %ymm1
	vmulps  %ymm0, %ymm1, %ymm2
	vaddps  (%r13), %ymm2, %ymm2
	vmovups %ymm2, (%r13)
	addq    $32, %r13
	addq    $32, %r15
	decq    %rax
	jnz     .L2v
	movq    %r11, %rax
.L2s:
	vmovsd  0(,%r15,8), %xmm1
	vmulsd  %ymm0, %xmm1, %xmm2
	vaddsd  (%r13), %xmm2, %xmm2
	vmovsd  %xmm2, (%r13)
	addq    $8, %r13
	addq    $8, %r15
	decq    %rax
	jnz     .L2s

	incq    %rbp
	cmpq    %r8, %rbp
	jl      .L2k

	incq    %rbx
	cmpq    %rsi, %rbx
	jl      .L2i

	# ================================================================
	# GEMM 3: G = E * F
	# G(ni x nl), E(ni x nj), F(nj x nl)
	# p=ni, q=nl, r=nj
	# ================================================================
	movq    %rcx, %rax
	shrq    $2, %rax
	movq    %rax, %r10        # r10 = nl/4
	movq    %rcx, %rax
	andq    $3, %rax
	movq    %rax, %r11        # r11 = nl%4

	movq    88(%rsp), %r12    # r12 = G base
	# E is in r9, F is at [rsp+64]
	movq    64(%rsp), %r13    # r13 = F base

	movq    $0, %rbx

.L3i:
	# &E[i*nj]
	movq    %rsi, %rax
	imulq   %rbx, %rax
	leaq    (%r9,%rax,8), %r14    # r14 = &E[i*nj]
	# &G[i*nl]
	movq    %rcx, %rax
	imulq   %rbx, %rax
	leaq    (%r12,%rax,8), %r15   # r15 = &G[i*nl]

	# Zero G row
	movq    %r10, %rax
	vpxor   %xmm1, %xmm1
	vbroadcastss %xmm1, %ymm1
.L3zv:
	vmovups %ymm1, (%r15)
	addq    $32, %r15
	decq    %rax
	jnz     .L3zv
	movq    %r11, %rax
.L3zs:
	vmovsd  %xmm1, (%r15)
	addq    $8, %r15
	decq    %rax
	jnz     .L3zs

	movq    $0, %rbp

.L3k:
	# &F[k*nl]
	movq    %rcx, %rax
	imulq   %rbp, %rax
	leaq    (%r13,%rax,8), %r13   # r13 = &F[k*nl]
	# E_val = E[i*nj+k]
	leaq    (%r14,%rbp,8), %rax   # rax = &E[i*nj+k]
	vmovsd  (%rax), %ymm0
	# G_row = &G[i*nl]
	movq    %rcx, %rax
	imulq   %rbx, %rax
	leaq    (%r12,%rax,8), %rax   # rax = &G[i*nl]
	movq    %rax, %r14            # r14 = &G[i*nl]

	movq    %r10, %rax
.L3v:
	vmovups 0(,%r13,8), %ymm1
	vmulps  %ymm0, %ymm1, %ymm2
	vaddps  (%r14), %ymm2, %ymm2
	vmovups %ymm2, (%r14)
	addq    $32, %r14
	addq    $32, %r13
	decq    %rax
	jnz     .L3v
	movq    %r11, %rax
.L3s:
	vmovsd  0(,%r13,8), %xmm1
	vmulsd  %ymm0, %xmm1, %xmm2
	vaddsd  (%r14), %xmm2, %xmm2
	vmovsd  %xmm2, (%r14)
	addq    $8, %r14
	addq    $8, %r13
	decq    %rax
	jnz     .L3s

	incq    %rbp
	cmpq    %rsi, %rbp
	jl      .L3k

	incq    %rbx
	cmpq    %rdi, %rbx
	jl      .L3i

	vzeroupper
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbp
	popq    %rbx
	ret
	.size mm3, .-mm3
