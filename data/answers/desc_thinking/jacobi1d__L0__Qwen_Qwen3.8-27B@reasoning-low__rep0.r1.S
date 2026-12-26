	.text
	.globl jacobi1d
	.type jacobi1d, @function
	.size jacobi1d, .-jacobi1d

	.section .rodata
	.align 32
.LC_inv3_vec:
	.quad 0x3FD5555555555555  # 1.0/3.0
	.quad 0x3FD5555555555555
	.quad 0x3FD5555555555555
	.quad 0x3FD5555555555555
	.section .text

jacobi1d:
	pushq   %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r11

	# System V: rdi=tsteps, rsi=n, rdx=A, rcx=B
	movq    %rdi, %r12    # r12 = tsteps
	movq    %rsi, %r13    # r13 = n
	movq    %rdx, %r14    # r14 = A
	movq    %rcx, %r15    # r15 = B

.L_outer:
	testq   %r12, %r12
	je      .L_done

	# Preload 1/3.0 vector constant
	vmovupd .LC_inv3_vec(%rip), %ymm0

	# ===== Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 =====
	movq    %r13, %rcx
	subq    $5, %rcx          # rcx = n - 5 (last valid i for 4-wide vector)
	movq    $1, %rax           # i = 1

.L_p1_vec:
	cmpq    %rcx, %rax
	jg      .L_p1_scalar

	leaq    (%r14, %rax, 8), %rdx   # A + i*8
	leaq    (%r15, %rax, 8), %r11   # B + i*8

	vmovupd -8(%rdx), %ymm1   # A[i-1 .. i+2]
	vmovupd  (%rdx), %ymm2    # A[i   .. i+3]
	vmovupd  8(%rdx), %ymm3   # A[i+1 .. i+4]

	vaddpd  %ymm2, %ymm1, %ymm1
	vaddpd  %ymm3, %ymm1, %ymm1
	vmulpd  %ymm0, %ymm1, %ymm1
	vmovupd %ymm1, (%r11)

	addq    $4, %rax
	jmp     .L_p1_vec

.L_p1_scalar:
	movq    %r13, %rcx
	decq    %rcx              # rcx = n - 1 (loop bound: i < n-1)

.L_p1_scalar_loop:
	cmpq    %rcx, %rax
	jge     .L_p2_start

	leaq    (%r14, %rax, 8), %rdx
	leaq    (%r15, %rax, 8), %r11

	vmovsd  -8(%rdx), %xmm1
	vaddsd   (%rdx), %xmm1, %xmm1
	vaddsd   8(%rdx), %xmm1, %xmm1
	vmulsd  %xmm0, %xmm1, %xmm1
	vmovsd  %xmm1, (%r11)

	addq    $1, %rax
	jmp     .L_p1_scalar_loop

	# ===== Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 =====
.L_p2_start:
	movq    %r13, %rcx
	subq    $5, %rcx          # rcx = n - 5
	movq    $1, %rax           # i = 1

.L_p2_vec:
	cmpq    %rcx, %rax
	jg      .L_p2_scalar

	leaq    (%r15, %rax, 8), %rdx   # B + i*8
	leaq    (%r14, %rax, 8), %r11   # A + i*8

	vmovupd -8(%rdx), %ymm1   # B[i-1 .. i+2]
	vmovupd  (%rdx), %ymm2    # B[i   .. i+3]
	vmovupd  8(%rdx), %ymm3   # B[i+1 .. i+4]

	vaddpd  %ymm2, %ymm1, %ymm1
	vaddpd  %ymm3, %ymm1, %ymm1
	vmulpd  %ymm0, %ymm1, %ymm1
	vmovupd %ymm1, (%r11)

	addq    $4, %rax
	jmp     .L_p2_vec

.L_p2_scalar:
	movq    %r13, %rcx
	decq    %rcx              # rcx = n - 1

.L_p2_scalar_loop:
	cmpq    %rcx, %rax
	jge     .L_outer_dec

	leaq    (%r15, %rax, 8), %rdx
	leaq    (%r14, %rax, 8), %r11

	vmovsd  -8(%rdx), %xmm1
	vaddsd   (%rdx), %xmm1, %xmm1
	vaddsd   8(%rdx), %xmm1, %xmm1
	vmulsd  %xmm0, %xmm1, %xmm1
	vmovsd  %xmm1, (%r11)

	addq    $1, %rax
	jmp     .L_p2_scalar_loop

.L_outer_dec:
	decq    %r12
	jmp     .L_outer

.L_done:
	vzeroupper
	popq    %r11
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

	.section .note.GNU-stack, "", @progbits
