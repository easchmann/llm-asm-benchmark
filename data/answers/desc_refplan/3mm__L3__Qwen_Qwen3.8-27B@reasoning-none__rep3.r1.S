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
	movq    72(%rsp),  %r12
	movq    80(%rsp),  %r13
	movq    88(%rsp),  %rbx
	movq    96(%rsp),  %r14
	movq    104(%rsp), %r15
	movq    112(%rsp), %r10
	movq    %r9,    %r11
	movq    %r8,   120(%rsp)

	# Helper macro-like approach: I'll write three separate loops.
	# P1: E(r11) = A(r12) * B(r13), sizes: rows=rdi, inner=rdx, cols=rsi
	# P2: F(rbx) = C(r14) * D(r15), sizes: rows=rsi, inner=nm(120(%rsp)), cols=rcx
	# P3: G(r10) = E(r11) * F(rbx), sizes: rows=rdi, inner=rsi, cols=rcx

	# P1
	movq    $0, %rbp
	.L1_i:
	cmpq    %rdi, %rbp
	jge     .L2_start
	movq    %rbp, %rax
	imulq   %rsi, %rax
	salq    $3, %rax
	leaq    (%r11,%rax), %rax
	movq    %rsi, %rcx
	shrq    $2, %rcx
	sall    $2, %rcx
	vpxor   %ymm0, %ymm0, %ymm0
	movq    %rax, %r8
	.L1_zv:
	cmpq    $0, %rcx
	jle     .L1_zs
	vmovups %ymm0, (%r8)
	addq    $32, %r8
	subq    $4, %rcx
	jg      .L1_zv
	.L1_zs:
	movq    %rsi, %rcx
	movq    %rsi, %r8
	shrq    $2, %r8
	sall    $2, %r8
	subq    %r8, %rcx
	.L1_zsl:
	cmpq    $0, %rcx
	jle     .L1_k
	movq    $0, (%r8)
	addq    $8, %r8
	decq    %rcx
	jg      .L1_zsl
	movq    $0, %rcx
	movq    %rbp, %r8
	imulq   %rdx, %r8
	salq    $3, %r8
	leaq    (%r12,%r8), %r8
	.L1_kl:
	cmpq    %rdx, %rcx
	jge     .L1_in
	vbroadcastsd (%r8,%rcx,8), %ymm0
	movq    %rcx, %r9
	imulq   %rsi, %r9
	salq    $3, %r9
	leaq    (%r13,%r9), %r9
	movq    %rsi, %r14
	shrq    $2, %r14
	sall    $2, %r14
	movq    %r9, %r15
	.L1_jv:
	cmpq    $0, %r14
	jle     .L1_js
	vmovups (%r15), %ymm1
	vmulps  %ymm0, %ymm1, %ymm1
	vaddps  (%rax), %ymm1, %ymm1
	vmovups %ymm1, (%rax)
	addq    $32, %r15
	addq    $32, %rax
	subq    $4, %r14
	jg      .L1_jv
	.L1_js:
	movq    %rsi, %r14
	movq    %rsi, %r15
	shrq    $2, %r15
	sall    $2, %r15
	subq    %r15, %r14
	.L1_jsl:
	cmpq    $0, %r14
	jle     .L1_kinc
	vmovsd  (%r9), %xmm1
	vmulsd  %xmm0, %xmm1, %xmm1
	vaddsd  (%rax), %xmm1, %xmm1
	vmovsd  %xmm1, (%rax)
	addq    $8, %r9
	addq    $8, %rax
	decq    %r14
	jg      .L1_jsl
	.L1_kinc:
	addq    $1, %rcx
	jmp     .L1_kl
	.L1_in:
	addq    $1, %rbp
	jmp     .L1_i

	# P2
.L2_start:
	movq    120(%rsp), %rax
	movq    $0, %rbp
	.L2_i:
	cmpq    %rsi, %rbp
	jge     .L3_start
	movq    %rbp, %rcx
	imulq   %rcx, %rcx
	salq    $3, %rcx
	leaq    (%rbx,%rcx), %rcx
	movq    %rcx, %rax
	shrq    $2, %rax
	sall    $2, %rax
	vpxor   %ymm0, %ymm0, %ymm0
	movq    %rcx, %r8
	.L2_zv:
	cmpq    $0, %rax
	jle     .L2_zs
	vmovups %ymm0, (%r8)
	addq    $32, %r8
	subq    $4, %rax
	jg      .L2_zv
	.L2_zs:
	movq    %rcx, %rax
	movq    %rcx, %r8
	shrq    $2, %r8
	sall    $2, %r8
	subq    %r8, %rax
	.L2_zsl:
	cmpq    $0, %rax
	jle     .L2_k
	movq    $0, (%r8)
	addq    $8, %r8
	decq    %rax
	jg      .L2_zsl
	movq    $0, %rax
	movq    %rbp, %r8
	imulq   %r8, %r8
	salq    $3, %r8
	leaq    (%r14,%r8), %r8
	movq    %rax, %r9
	.L2_kl:
	cmpq    %r9, %rax
	jge     .L2_in
	vbroadcastsd (%r8,%rax,8), %ymm0
	movq    %rax, %r14
	imulq   %rcx, %r14
	salq    $3, %r14
	leaq    (%r15,%r14), %r14
	movq    %rcx, %r15
	shrq    $2, %r15
	sall    $2, %r15
	movq    %r14, %r8
	.L2_jv:
	cmpq    $0, %r15
	jle     .L2_js
	vmovups (%r8), %ymm1
	vmulps  %ymm0, %ymm1, %ymm1
	vaddps  (%rcx), %ymm1, %ymm1
	vmovups %ymm1, (%rcx)
	addq    $32, %r8
	addq    $32, %rcx
	subq    $4, %r15
	jg      .L2_jv
	.L2_js:
	movq    %rcx, %r15
	movq    %rcx, %r8
	shrq    $2, %r8
	sall    $2, %r8
	subq    %r8, %r15
	.L2_jsl:
	cmpq    $0, %r15
	jle     .L2_kinc
	vmovsd  (%r14), %xmm1
	vmulsd  %xmm0, %xmm1, %xmm1
	vaddsd  (%rcx), %xmm1, %xmm1
	vmovsd  %xmm1, (%rcx)
	addq    $8, %r14
	addq    $8, %rcx
	decq    %r15
	jg      .L2_jsl
	.L2_kinc:
	addq    $1, %rax
	jmp     .L2_kl
	.L2_in:
	addq    $1, %rbp
	jmp     .L2_i

	# P3
.L3_start:
	movq    $0, %rbp
	.L3_i:
	cmpq    %rdi, %rbp
	jge     .L_done
	movq    %rbp, %rax
	imulq   %rcx, %rax
	salq    $3, %rax
	leaq    (%r10,%rax), %rax
	movq    %rcx, %r8
	shrq    $2, %r8
	sall    $2, %r8
	vpxor   %ymm0, %ymm0, %ymm0
	movq    %rax, %r9
	.L3_zv:
	cmpq    $0, %r8
	jle     .L3_zs
	vmovups %ymm0, (%r9)
	addq    $32, %r9
	subq    $4, %r8
	jg      .L3_zv
	.L3_zs:
	movq    %rcx, %r8
	movq    %rcx, %r9
	shrq    $2, %r9
	sall    $2, %r9
	subq    %r9, %r8
	.L3_zsl:
	cmpq    $0, %r8
	jle     .L3_k
	movq    $0, (%r9)
	addq    $8, %r9
	decq    %r8
	jg      .L3_zsl
	movq    $0, %r8
	movq    %rbp, %r9
	imulq   %rsi, %r9
	salq    $3, %r9
	leaq    (%r11,%r9), %r9
	movq    %r8, %r14
	.L3_kl:
	cmpq    %rsi, %r8
	jge     .L3_in
	vbroadcastsd (%r9,%r8,8), %ymm0
	movq    %r8, %r15
	imulq   %rcx, %r15
	salq    $3, %r15
	leaq    (%rbx,%r15), %r15
	movq    %rcx, %r10
	shrq    $2, %r10
	sall    $2, %r10
	movq    %r15, %r8
	.L3_jv:
	cmpq    $0, %r10
	jle     .L3_js
	vmovups (%r8), %ymm1
	vmulps  %ymm0, %ymm1, %ymm1
	vaddps  (%rax), %ymm1, %ymm1
	vmovups %ymm1, (%rax)
	addq    $32, %r8
	addq    $32, %rax
	subq    $4, %r10
	jg      .L3_jv
	.L3_js:
	movq    %rcx, %r10
	movq    %rcx, %r8
	shrq    $2, %r8
	sall    $2, %r8
	subq    %r8, %r10
	.L3_jsl:
	cmpq    $0, %r10
	jle     .L3_kinc
	vmovsd  (%r15), %xmm1
	vmulsd  %xmm0, %xmm1, %xmm1
	vaddsd  (%rax), %xmm1, %xmm1
	vmovsd  %xmm1, (%rax)
	addq    $8, %r15
	addq    $8, %rax
	decq    %r10
	jg      .L3_jsl
	.L3_kinc:
	addq    $1, %r8
	jmp     .L3_kl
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
