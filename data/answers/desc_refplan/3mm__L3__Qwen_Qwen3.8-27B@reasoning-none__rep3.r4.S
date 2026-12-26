	.text
	.globl mm3
	.type mm3, @function

mm3:
	pushq   %r15
	pushq   %r14
	pushq   %r13
	pushq   %r12
	pushq   %rbx
	pushq   %rbp
	pushq   %r10
	pushq   %r11

	# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
	# After 8 pushes, offsets are 72, 80, 88, 96, 104, 112
	movq    72(%rsp),  %r12    # A
	movq    80(%rsp),  %r13    # B
	movq    88(%rsp),  %r11    # F
	movq    96(%rsp),  %r10    # C
	movq    104(%rsp), %r14    # D
	movq    112(%rsp), %r15    # G

	# P1: E = A * B  (ni x nj = ni x nk * nk x nj)
	# rdi=ni, rsi=nj, rdx=nk, r9=E, r12=A, r13=B
	movq    $0, %rbp
.Lp1_i:
	cmpq    %rdi, %rbp
	jge     .Lp2_start

	# rax = &E[rbp][0]
	movq    %rbp, %rax
	imulq   %rsi, %rax
	salq    $3, %rax
	leaq    (%r9,%rax), %rax

	# Zero E row
	movq    %rsi, %rcx
	shrq    $2, %rcx
.Lp1_zv:
	testq   %rcx, %rcx
	jle     .Lp1_zs
	vpxor   %ymm0, %ymm0, %ymm0
	vmovups %ymm0, (%rax)
	addq    $32, %rax
	decq    %rcx
	jg      .Lp1_zv
.Lp1_zs:
	movq    %rsi, %rcx
	andq    $3, %rcx
.Lp1_zsl:
	testq   %rcx, %rcx
	jle     .Lp1_k
	movq    $0, (%rax)
	addq    $8, %rax
	decq    %rcx
	jg      .Lp1_zsl

	# K loop
	movq    $0, %rcx
.Lp1_k:
	cmpq    %rdx, %rcx
	jge     .Lp1_next_i

	# broadcast A[rbp][rcx]
	movq    %rbp, %rax
	imulq   %rdx, %rax
	addq    %rcx, %rax
	salq    $3, %rax
	leaq    (%r12,%rax), %rax
	vbroadcastsd (%rax), %ymm0

	# B row pointer
	movq    %rcx, %rax
	imulq   %rsi, %rax
	salq    $3, %rax
	leaq    (%r13,%rax), %rax
	movq    %rax, %r14

	# E row pointer again
	movq    %rbp, %rax
	imulq   %rsi, %rax
	salq    $3, %rax
	leaq    (%r9,%rax), %rax
	movq    %rax, %r15

	# J vector loop
	movq    %rsi, %rcx
	shrq    $2, %rcx
.Lp1_jv:
	testq   %rcx, %rcx
	jle     .Lp1_js
	vmovups (%r14), %ymm1
	vmulpd  %ymm0, %ymm1, %ymm1
	vaddpd  (%r15), %ymm1, %ymm1
	vmovups %ymm1, (%r15)
	addq    $32, %r14
	addq    $32, %r15
	decq    %rcx
	jg      .Lp1_jv

	# J scalar loop
	movq    %rsi, %rcx
	andq    $3, %rcx
.Lp1_js:
	testq   %rcx, %rcx
	jle     .Lp1_knext
	vmovsd  (%r14), %xmm1
	vmulsd  %xmm0, %xmm1, %xmm1
	vaddsd  (%r15), %xmm1, %xmm1
	vmovsd  %xmm1, (%r15)
	addq    $8, %r14
	addq    $8, %r15
	decq    %rcx
	jg      .Lp1_js

.Lp1_knext:
	addq    $1, %rcx
	jmp     .Lp1_k
.Lp1_next_i:
	addq    $1, %rbp
	jmp     .Lp1_i

	# P2: F = C * D  (nj x nl = nj x nm * nm x nl)
	# rsi=nj, rcx=nl, r8=nm, r11=F, r10=C, r14=D
.Lp2_start:
	movq    $0, %rbp
.Lp2_i:
	cmpq    %rsi, %rbp
	jge     .Lp3_start

	# rax = &F[rbp][0]
	movq    %rbp, %rax
	imulq   %rcx, %rax
	salq    $3, %rax
	leaq    (%r11,%rax), %rax

	# Zero F row
	movq    %rcx, %r12
	shrq    $2, %r12
.Lp2_zv:
	testq   %r12, %r12
	jle     .Lp2_zs
	vpxor   %ymm0, %ymm0, %ymm0
	vmovups %ymm0, (%rax)
	addq    $32, %rax
	decq    %r12
	jg      .Lp2_zv
.Lp2_zs:
	movq    %rcx, %r12
	andq    $3, %r12
.Lp2_zsl:
	testq   %r12, %r12
	jle     .Lp2_k
	movq    $0, (%rax)
	addq    $8, %rax
	decq    %r12
	jg      .Lp2_zsl

	# K loop over nm
	movq    $0, %r12
.Lp2_k:
	cmpq    %r8, %r12
	jge     .Lp2_next_i

	# broadcast C[rbp][r12]
	movq    %rbp, %rax
	imulq   %r8, %rax
	addq    %r12, %rax
	salq    $3, %rax
	leaq    (%r10,%rax), %rax
	vbroadcastsd (%rax), %ymm0

	# D row pointer
	movq    %r12, %rax
	imulq   %rcx, %rax
	salq    $3, %rax
	leaq    (%r14,%rax), %rax
	movq    %rax, %r13

	# F row pointer
	movq    %rbp, %rax
	imulq   %rcx, %rax
	salq    $3, %rax
	leaq    (%r11,%rax), %rax
	movq    %rax, %r15

	# J vector loop over nl
	movq    %rcx, %r12
	shrq    $2, %r12
.Lp2_jv:
	testq   %r12, %r12
	jle     .Lp2_js
	vmovups (%r13), %ymm1
	vmulpd  %ymm0, %ymm1, %ymm1
	vaddpd  (%r15), %ymm1, %ymm1
	vmovups %ymm1, (%r15)
	addq    $32, %r13
	addq    $32, %r15
	decq    %r12
	jg      .Lp2_jv

	# J scalar loop
	movq    %rcx, %r12
	andq    $3, %r12
.Lp2_js:
	testq   %r12, %r12
	jle     .Lp2_knext
	vmovsd  (%r13), %xmm1
	vmulsd  %xmm0, %xmm1, %xmm1
	vaddsd  (%r15), %xmm1, %xmm1
	vmovsd  %xmm1, (%r15)
	addq    $8, %r13
	addq    $8, %r15
	decq    %r12
	jg      .Lp2_js

.Lp2_knext:
	addq    $1, %r12
	jmp     .Lp2_k
.Lp2_next_i:
	addq    $1, %rbp
	jmp     .Lp2_i

	# P3: G = E * F  (ni x nl = ni x nj * nj x nl)
	# rdi=ni, rsi=nj, rcx=nl, r9=E, r11=F, r15=G
.Lp3_start:
	movq    $0, %rbp
.Lp3_i:
	cmpq    %rdi, %rbp
	jge     .Lp3_done

	# rax = &G[rbp][0]
	movq    %rbp, %rax
	imulq   %rcx, %rax
	salq    $3, %rax
	leaq    (%r15,%rax), %rax

	# Zero G row
	movq    %rcx, %r12
	shrq    $2, %r12
.Lp3_zv:
	testq   %r12, %r12
	jle     .Lp3_zs
	vpxor   %ymm0, %ymm0, %ymm0
	vmovups %ymm0, (%rax)
	addq    $32, %rax
	decq    %r12
	jg      .Lp3_zv
.Lp3_zs:
	movq    %rcx, %r12
	andq    $3, %r12
.Lp3_zsl:
	testq   %r12, %r12
	jle     .Lp3_k
	movq    $0, (%rax)
	addq    $8, %rax
	decq    %r12
	jg      .Lp3_zsl

	# K loop over nj
	movq    $0, %r12
.Lp3_k:
	cmpq    %rsi, %r12
	jge     .Lp3_next_i

	# broadcast E[rbp][r12]
	movq    %rbp, %rax
	imulq   %rsi, %rax
	addq    %r12, %rax
	salq    $3, %rax
	leaq    (%r9,%rax), %rax
	vbroadcastsd (%rax), %ymm0

	# F row pointer
	movq    %r12, %rax
	imulq   %rcx, %rax
	salq    $3, %rax
	leaq    (%r11,%rax), %rax
	movq    %rax, %r13

	# G row pointer
	movq    %rbp, %rax
	imulq   %rcx, %rax
	salq    $3, %rax
	leaq    (%r15,%rax), %rax
	movq    %rax, %r14

	# J vector loop over nl
	movq    %rcx, %r12
	shrq    $2, %r12
.Lp3_jv:
	testq   %r12, %r12
	jle     .Lp3_js
	vmovups (%r13), %ymm1
	vmulpd  %ymm0, %ymm1, %ymm1
	vaddpd  (%r14), %ymm1, %ymm1
	vmovups %ymm1, (%r14)
	addq    $32, %r13
	addq    $32, %r14
	decq    %r12
	jg      .Lp3_jv

	# J scalar loop
	movq    %rcx, %r12
	andq    $3, %r12
.Lp3_js:
	testq   %r12, %r12
	jle     .Lp3_knext
	vmovsd  (%r13), %xmm1
	vmulsd  %xmm0, %xmm1, %xmm1
	vaddsd  (%r14), %xmm1, %xmm1
	vmovsd  %xmm1, (%r14)
	addq    $8, %r13
	addq    $8, %r14
	decq    %r12
	jg      .Lp3_js

.Lp3_knext:
	addq    $1, %r12
	jmp     .Lp3_k
.Lp3_next_i:
	addq    $1, %rbp
	jmp     .Lp3_i

.Lp3_done:
	vzeroupper
	popq    %r11
	popq    %r10
	popq    %rbp
	popq    %rbx
	popq    %r12
	popq    %r13
	popq    %r14
	popq    %r15
	ret

	.size mm3, .-mm3
