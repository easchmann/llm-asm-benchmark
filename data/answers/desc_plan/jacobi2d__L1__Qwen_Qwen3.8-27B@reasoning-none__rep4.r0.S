	.section .text
	.globl jacobi2d
	.type jacobi2d, @function

jacobi2d:
	pushq   %rbx
	pushq   %rbp
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r11
	subq    $8, %rsp

	movq    %rdx, %r12
	movq    %rcx, %r13
	movq    %rsi, %r14
	movq    %rdi, %r15

	cmpq    $0, %r15
	jle     .L_ret
	cmpl    $3, %r14
	jl      .L_ret

	movq    %r14, %rax
	shlq    $3, %rax
	movq    %rax, %rbp

	movq    %r14, %r11
	subq    $2, %r11

	movabs  $0x3FCCCCCCCCCCCDFF, %rax
	movq    %rax, -16(%rsp)

.L_outer:
	# Pass 1: B <- A
	movq    $1, %r14
.L_r1:
	cmpq    %r11, %r14
	jg      .L_p1done
	movq    %r14, %rax
	imulq   %rbp, %rax
	leaq    (%r12, %rax), %rbx
	leaq    (%r13, %rax), %r8
	leaq    (%rbx, -%rbp), %r9
	leaq    (%rbx, %rbp), %r10
	movq    $1, %rax
.L_c1:
	cmpq    %r11, %rax
	jg      .L_r1inc
	movq    %rax, %rcx
	shlq    $3, %rcx
	leaq    (%rbx, %rcx), %rdx
	leaq    (%r8, %rcx), %rsi
	movsd   (%rdx), %xmm0
	movsd   -8(%rdx), %xmm1
	movsd   8(%rdx), %xmm2
	leaq    (%r9, %rcx), %rax
	movsd   (%rax), %xmm3
	leaq    (%r10, %rcx), %rax
	movsd   (%rax), %xmm4
	addpd   %xmm1, %xmm0
	addpd   %xmm2, %xmm0
	addpd   %xmm3, %xmm0
	addpd   %xmm4, %xmm0
	mulsd   -16(%rsp), %xmm0
	movsd   %xmm0, (%rsi)
	incl    %rax
	jmp     .L_c1
.L_r1inc:
	incl    %r14
	jmp     .L_r1
.L_p1done:
	# Pass 2: A <- B
	movq    $1, %r14
.L_r2:
	cmpq    %r11, %r14
	jg      .L_p2done
	movq    %r14, %rax
	imulq   %rbp, %rax
	leaq    (%r13, %rax), %rbx
	leaq    (%r12, %rax), %r8
	leaq    (%rbx, -%rbp), %r9
	leaq    (%rbx, %rbp), %r10
	movq    $1, %rax
.L_c2:
	cmpq    %r11, %rax
	jg      .L_r2inc
	movq    %rax, %rcx
	shlq    $3, %rcx
	leaq    (%rbx, %rcx), %rdx
	leaq    (%r8, %rcx), %rsi
	movsd   (%rdx), %xmm0
	movsd   -8(%rdx), %xmm1
	movsd   8(%rdx), %xmm2
	leaq    (%r9, %rcx), %rax
	movsd   (%rax), %xmm3
	leaq    (%r10, %rcx), %rax
	movsd   (%rax), %xmm4
	addpd   %xmm1, %xmm0
	addpd   %xmm2, %xmm0
	addpd   %xmm3, %xmm0
	addpd   %xmm4, %xmm0
	mulsd   -16(%rsp), %xmm0
	movsd   %xmm0, (%rsi)
	incl    %rax
	jmp     .L_c2
.L_r2inc:
	incl    %r14
	jmp     .L_r2
.L_p2done:
	decq    %r15
	jg      .L_outer
.L_ret:
	addq    $8, %rsp
	popq    %r11
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbp
	popq    %rbx
	ret
	.size jacobi2d, .-jacobi2d
