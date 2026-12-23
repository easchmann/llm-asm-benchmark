	.text
	.globl mm3
	.type mm3, @function

mm3:
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %rbx
	pushq   %rbp
	pushq   %r10
	pushq   %r11

	# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
	# stack: 8=A, 16=B, 24=F, 32=C, 40=D, 48=G
	# After 8 pushes, rsp offset increases by 64
	# So A is at 8+64=72, B at 80, F at 88, C at 96, D at 104, G at 112

	movq    72(%rsp),  %r12    # A
	movq    80(%rsp),  %r13    # B
	movq    88(%rsp),  %rbx    # F
	movq    96(%rsp),  %r14    # C
	movq    104(%rsp), %r15    # D
	movq    112(%rsp), %r10    # G
	movq    %r9,       %r11    # E
	movq    %r8,       %r8     # nm (already in r8)

	# P1: E = A * B, E is ni x nj, A is ni x nk, B is nk x nj
	# rdi=ni, rsi=nj, rdx=nk
	movq    $0, %rbp
	.L1_i:
	cmpq    %rdi, %rbp
	jge     .L2_start

	# Compute E row pointer
	movq    %rbp, %rax
	imulq   %rsi, %rax
	salq    $3, %rax
	leaq    (%r11,%rax), %rax    # rax = &E[i][0]

	# Zero out row i of E
	movq    %rsi, %rcx
	shrq    $2, %rcx
	sall    $5, %rcx            # bytes for vector part = 32 * (nj/4)
	vpxor   %ymm0, %ymm0, %ymm0
	movq    %rax, %rdx           # ddx = pointer for zeroing (will use rdx temporarily? No, rdx=nk)
	# Use a different register. Let's use r14 for pointer.
	# But r14=C. Let me use %r13 temporarily? No, r13=B.
	# I'll just use the same pattern: keep track with a local register.
	# Let me use %rax as base and advance a copy.

	movq    %rax, %r14
	.L1_zv:
	testq   %rcx, %rcx
	jle     .L1_zs
	vmovups %ymm0, (%r14)
	addq    $32, %r14
	subq    $32, %rcx
	jg      .L1_zv
	.L1_zs:
	# r14 = &E[i][4*(nj/4)]
	# scalar count = nj - 4*(nj/4)
	movq    %rsi, %rcx
	shrq    $2, %rcx
	sall    $2, %rcx
	subq    %rcx, %rsi           # no! Don't modify rsi
	# Fix:
	movq    %rsi, %r13
	shrq    $2, %r13
	sall    $2, %r13
	movq    %rsi, %rcx
	subq    %r13, %rcx          # rcx = scalar count
	movq    %rsi, %r13
	# r14 already points to start of scalar part
	.L1_zsl:
	testq   %rcx, %rcx
	jle     .L1_k
	movq    $0, (%r14)
	addq    $8, %r14
	decq    %rcx
	jg      .L1_zsl

	# K loop: for k=0..nk-1
	movq    $0, %rcx
	.L1_k:
	cmpq    %rdx, %rcx           # rdx = nk
	jge     .L1_in

	# Broadcast A[i][k]
	movq    %rbp, %rax
	imulq   %rdx, %rax
	salq    $3, %rax
	leaq    (%r12,%rax,%rcx,8), %rax   # &A[i][k]
	vbroadcastsd (%rax), %ymm0

	# J loop: for j=0..nj-1, E[i][j] += A[i][k] * B[k][j]
	movq    %rcx, %r13
	imulq   %rsi, %r13
	salq    $3, %r13
	leaq    (%r13,%r13), %r13    # no, B row k starts at k*nj*8
	# Fix: B[k][0] = B + k*nj*8
	movq    %rcx, %rax
	imulq   %rsi, %rax
	salq    $3, %rax
	leaq    (%r12,%rax), %rax    # &B[k][0]
	movq    %rax, %r14

	movq    %rsi, %rax
	shrq    $2, %rax
	sall    $2, %rax
	movq    %rax, %r15           # r15 = vector count (number of 4-element vectors)
	movq    %rsi, %rax
	subq    %r15, %rax
	movq    %rsi, %r15
	movq    %rsi, %rax           # save nj
	subq    %rax, %rax           # no
	# Simpler:
	movq    %rsi, %r15
	shrq    $2, %r15
	# r15 = nj/4 (number of vector iterations)
	movq    %rax, %r13           # r13 = &B[k][0]

	# E row pointer is at original rax from before, but we lost it.
	# Let me recompute: E[i][0]
	movq    %rbp, %rax
	imulq   %rsi, %rax
	salq    $3, %rax
	leaq    (%r11,%rax), %rax    # rax = &E[i][0]

	.L1_jv:
	testq   %r15, %r15
	jle     .L1_js
	vmovups (%r13), %ymm1
	vmulps  %ymm0, %ymm1, %ymm1
	vaddps  (%rax), %ymm1, %ymm1
	vmovups %ymm1, (%rax)
	addq    $32, %r13
	addq    $32, %rax
	subq    $1, %r15
	jg      .L1_jv

	.L1_js:
	# Scalar tail
	movq    %rsi, %rax
	shrq    $2, %rax
	sall    $2, %rax
	movq    %rsi, %rcx
	subq    %rax, %rcx          # scalar count

	.L1_jsl:
	testq   %rcx, %rcx
	jle     .L1_kinc
	vmovsd  (%r13), %xmm1
	vmulsd  %xmm0, %xmm1, %xmm1
	vaddsd  (%rax), %xmm1, %xmm1
	vmovsd  %xmm1, (%rax)
	addq    $8, %r13
	addq    $8, %rax
	decq    %rcx
	jg      .L1_jsl

	.L1_kinc:
	addq    $1, %rcx
	jmp     .L1_k

	.L1_in:
	addq    $1, %rbp
	jmp     .L1_i

	# P2: F = C * D, F is nj x nl, C is nj x nm, D is nm x nl
	# rsi=nj, r8=nm, rcx=nl
.L2_start:
	movq    $0, %rbp
	.L2_i:
	cmpq    %rsi, %rbp
	jge     .L3_start

	# Compute F row pointer
	movq    %rbp, %rax
	imulq   %rcx, %rax
	salq    $3, %rax
	leaq    (%rbx,%rax), %rax    # rax = &F[i][0]

	# Zero row
	movq    %rcx, %r14
	shrq    $2, %r14
	sall    $5, %r14
	vpxor   %ymm0, %ymm0, %ymm0
	movq    %rax, %r15
	.L2_zv:
	testq   %r14, %r14
	jle     .L2_zs
	vmovups %ymm0, (%r15)
	addq    $32, %r15
	subq    $32, %r14
	jg      .L2_zv
	.L2_zs:
	movq    %rcx, %rax
	shrq    $2, %rax
	sall    $2, %rax
	movq    %rcx, %r14
	subq    %rax, %r14
	.L2_zsl:
	testq   %r14, %r14
	jle     .L2_k
	movq    $0, (%r15)
	addq    $8, %r15
	decq    %r14
	jg      .L2_zsl

	# K loop: for k=0..nm-1
	movq    $0, %r14
	.L2_k:
	cmpq    %r8, %r14            # r8 = nm
	jge     .L2_in

	# Broadcast C[i][k]
	movq    %rbp, %rax
	imulq   %r8, %rax
	salq    $3, %rax
	leaq    (%r14,%rax), %rax    # no, C[i][k] = C + i*nm + k
	# C is at r14, so:
	movq    %rbp, %rax
	imulq   %r8, %rax
	addq    %r14, %rax
	salq    $3, %rax
	leaq    (%r14,%rax), %rax    # &C[i][k]
	vbroadcastsd (%rax), %ymm0

	# J loop: for j=0..nl-1, F[i][j] += C[i][k] * D[k][j]
	# D[k][0] = D + k*nl*8
	movq    %r14, %rax
	imulq   %rcx, %rax
	salq    $3, %rax
	leaq    (%r15,%rax), %rax    # &D[k][0]
	movq    %rax, %r13

	# F row pointer
	movq    %rbp, %rax
	imulq   %rcx, %rax
	salq    $3, %rax
	leaq    (%rbx,%rax), %rax    # rax = &F[i][0]

	movq    %rcx, %r15
	shrq    $2, %r15

	.L2_jv:
	testq   %r15, %r15
	jle     .L2_js
	vmovups (%r13), %ymm1
	vmulps  %ymm0, %ymm1, %ymm1
	vaddps  (%rax), %ymm1, %ymm1
	vmovups %ymm1, (%rax)
	addq    $32, %r13
	addq    $32, %rax
	subq    $1, %r15
	jg      .L2_jv

	.L2_js:
	movq    %rcx, %rax
	shrq    $2, %rax
	sall    $2, %rax
	movq    %rcx, %r14
	subq    %rax, %r14

	.L2_jsl:
	testq   %r14, %r14
	jle     .L2_kinc
	vmovsd  (%r13), %xmm1
	vmulsd  %xmm0, %xmm1, %xmm1
	vaddsd  (%rax), %xmm1, %xmm1
	vmovsd  %xmm1, (%rax)
	addq    $8, %r13
	addq    $8, %rax
	decq    %r14
	jg      .L2_jsl

	.L2_kinc:
	addq    $1, %r14
	jmp     .L2_k

	.L2_in:
	addq    $1, %rbp
	jmp     .L2_i

	# P3: G = E * F, G is ni x nl, E is ni x nj, F is nj x nl
	# rdi=ni, rsi=nj, rcx=nl
.L3_start:
	movq    $0, %rbp
	.L3_i:
	cmpq    %rdi, %rbp
	jge     .L_done

	# Compute G row pointer
	movq    %rbp, %rax
	imulq   %rcx, %rax
	salq    $3, %rax
	leaq    (%r10,%rax), %rax    # rax = &G[i][0]

	# Zero row
	movq    %rcx, %r14
	shrq    $2, %r14
	sall    $5, %r14
	vpxor   %ymm0, %ymm0, %ymm0
	movq    %rax, %r15
	.L3_zv:
	testq   %r14, %r14
	jle     .L3_zs
	vmovups %ymm0, (%r15)
	addq    $32, %r15
	subq    $32, %r14
	jg      .L3_zv
	.L3_zs:
	movq    %rcx, %rax
	shrq    $2, %rax
	sall    $2, %rax
	movq    %rcx, %r14
	subq    %rax, %r14
	.L3_zsl:
	testq   %r14, %r14
	jle     .L3_k
	movq    $0, (%r15)
	addq    $8, %r15
	decq    %r14
	jg      .L3_zsl

	# K loop: for k=0..nj-1
	movq    $0, %r14
	.L3_k:
	cmpq    %rsi, %r14           # rsi = nj
	jge     .L3_in

	# Broadcast E[i][k]
	movq    %rbp, %rax
	imulq   %rsi, %rax
	addq    %r14, %rax
	salq    $3, %rax
	leaq    (%r11,%rax), %rax    # &E[i][k]
	vbroadcastsd (%rax), %ymm0

	# J loop: for j=0..nl-1, G[i][j] += E[i][k] * F[k][j]
	# F[k][0] = F + k*nl*8
	movq    %r14, %rax
	imulq   %rcx, %rax
	salq    $3, %rax
	leaq    (%rbx,%rax), %rax    # &F[k][0]
	movq    %rax, %r13

	# G row pointer
	movq    %rbp, %rax
	imulq   %rcx, %rax
	salq    $3, %rax
	leaq    (%r10,%rax), %rax    # rax = &G[i][0]

	movq    %rcx, %r15
	shrq    $2, %r15

	.L3_jv:
	testq   %r15, %r15
	jle     .L3_js
	vmovups (%r13), %ymm1
	vmulps  %ymm0, %ymm1, %ymm1
	vaddps  (%rax), %ymm1, %ymm1
	vmovups %ymm1, (%rax)
	addq    $32, %r13
	addq    $32, %rax
	subq    $1, %r15
	jg      .L3_jv

	.L3_js:
	movq    %rcx, %rax
	shrq    $2, %rax
	sall    $2, %rax
	movq    %rcx, %r14
	subq    %rax, %r14

	.L3_jsl:
	testq   %r14, %r14
	jle     .L3_kinc
	vmovsd  (%r13), %xmm1
	vmulsd  %xmm0, %xmm1, %xmm1
	vaddsd  (%rax), %xmm1, %xmm1
	vmovsd  %xmm1, (%rax)
	addq    $8, %r13
	addq    $8, %rax
	decq    %r14
	jg      .L3_jsl

	.L3_kinc:
	addq    $1, %r14
	jmp     .L3_k

	.L3_in:
	addq    $1, %rbp
	jmp     .L3_i

.L_done:
	vzeroupper
	popq    %r11
	popq    %r10
	popq    %rbp
	popq    %rbx
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	ret

	.size mm3, .-mm3
