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
	pushq   %r10
	pushq   %r9
	pushq   %r8
	subq    $32, %rsp

	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	movq    %rdx, %r12          # A base
	movq    %rcx, %r13          # B base
	movq    %rsi, %r14          # n
	movq    %rdi, %r15          # tsteps

	cmpq    $0, %r15
	jle     .L_ret
	cmpq    $3, %r14
	jl      .L_ret

	# stride = n * 8 bytes
	movq    %r14, %rax
	shlq    $3, %rax
	movq    %rax, %rbp

	# n_inner = n - 2
	movq    %r14, %r11
	subq    $2, %r11

	# constant 0.2 as double (0x3FCCCCCCCCCCCD00)
	# Using movabs with the bit pattern
	movabs  $0x3FCCCCCCCCCCCD00, %rax
	movq    %rax, -8(%rsp)

.L_outer:
	# Pass 1: B <- A
	movq    $1, %r14
.L_r1:
	cmpq    %r11, %r14
	jg      .L_p1done
	movq    %r14, %rax
	imulq   %rbp, %rax
	leaq    (%r12, %rax), %rbx       # src_row = A + i*stride
	leaq    (%r13, %rax), %r8        # dst_row = B + i*stride
	movq    %rbx, %r9
	subq    %rbp, %r9                 # src_prev = src_row - stride
	leaq    (%rbx, %rbp), %r10       # src_next = src_row + stride

	movq    $1, %r15
.L_c1:
	cmpq    %r11, %r15
	jg      .L_r1inc
	movq    %r15, %rax
	shlq    $3, %rax
	leaq    (%rbx, %rax), %rdx       # &A[i][j]
	leaq    (%r8, %rax), %rsi        # &B[i][j]

	movsd   (%rdx), %xmm0
	movsd   -8(%rdx), %xmm1
	movsd   8(%rdx), %xmm2
	leaq    (%r9, %rax), %rax
	movsd   (%rax), %xmm3
	leaq    (%r10, %rax), %rax
	movsd   (%rax), %xmm4

	addpd   %xmm1, %xmm0
	addpd   %xmm2, %xmm0
	addpd   %xmm3, %xmm0
	addpd   %xmm4, %xmm0
	mulsd   -8(%rsp), %xmm0
	movsd   %xmm0, (%rsi)

	addq    $1, %r15
	jmp     .L_c1
.L_r1inc:
	addq    $1, %r14
	jmp     .L_r1
.L_p1done:

	# Pass 2: A <- B
	movq    $1, %r14
.L_r2:
	cmpq    %r11, %r14
	jg      .L_p2done
	movq    %r14, %rax
	imulq   %rbp, %rax
	leaq    (%r13, %rax), %rbx       # src_row = B + i*stride
	leaq    (%r12, %rax), %r8        # dst_row = A + i*stride
	movq    %rbx, %r9
	subq    %rbp, %r9                 # src_prev
	leaq    (%rbx, %rbp), %r10       # src_next

	movq    $1, %r15
.L_c2:
	cmpq    %r11, %r15
	jg      .L_r2inc
	movq    %r15, %rax
	shlq    $3, %rax
	leaq    (%rbx, %rax), %rdx       # &B[i][j]
	leaq    (%r8, %rax), %rsi        # &A[i][j]

	movsd   (%rdx), %xmm0
	movsd   -8(%rdx), %xmm1
	movsd   8(%rdx), %xmm2
	leaq    (%r9, %rax), %rax
	movsd   (%rax), %xmm3
	leaq    (%r10, %rax), %rax
	movsd   (%rax), %xmm4

	addpd   %xmm1, %xmm0
	addpd   %xmm2, %xmm0
	addpd   %xmm3, %xmm0
	addpd   %xmm4, %xmm0
	mulsd   -8(%rsp), %xmm0
	movsd   %xmm0, (%rsi)

	addq    $1, %r15
	jmp     .L_c2
.L_r2inc:
	addq    $1, %r14
	jmp     .L_r2
.L_p2done:

	subq    $1, %r15
	jg      .L_outer

.L_ret:
	addq    $32, %rsp
	popq    %r8
	popq    %r9
	popq    %r10
	popq    %r11
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbp
	popq    %rbx
	ret
	.size jacobi2d, .-jacobi2d
