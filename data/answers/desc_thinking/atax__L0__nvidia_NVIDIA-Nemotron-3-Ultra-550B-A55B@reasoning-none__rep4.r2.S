.section .text
.globl atax
.type atax, @function
.align 16

atax:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save parameters in callee-saved registers
    movq    %rdi, %r15       # m
    movq    %rsi, %r14       # n
    movq    %rdx, %r13       # A
    movq    %rcx, %r12       # x
    movq    %r8,  %rbp       # y
    movq    %r9,  %rbx       # tmp

    # Initialize y[0..n-1] = 0.0
    testq   %r14, %r14
    jle     .L_y_done
    xorl    %eax, %eax
    pxor    %xmm0, %xmm0
.L_y_init:
    cmpq    %r14, %rax
    jge     .L_y_done
    leaq    1(%rax), %rdx
    cmpq    %r14, %rdx
    jl      .L_y_init_vec2
    movupd  %xmm0, (%rbp, %rax, 8)
    addq    $2, %rax
    jmp     .L_y_init
.L_y_init_vec2:
    movupd  %xmm0, (%rbp, %rax, 8)
    addq    $2, %rax
    jmp     .L_y_init
.L_y_done:

    # Main loop over i = 0..m-1
    xorq    %rdi, %rdi       # i = 0
.L_i_loop:
    cmpq    %r15, %rdi
    jge     .L_i_end

    # Compute row base: &A[i*n]
    movq    %rdi, %rax
    imulq   %r14, %rax       # rax = i * n
    leaq    (%r13, %rax, 8), %r10  # r10 = &A[i*n]

    # tmp[i] = 0; compute dot product of row i with x
    pxor    %xmm2, %xmm2     # accumulator for tmp[i] (xmm2)
    xorq    %rax, %rax       # j = 0
.L_j_loop1:
    cmpq    %r14, %rax
    jge     .L_j_loop1_end

    # Vectorized: process 4 doubles per iteration
    leaq    (%rax), %r11
    addq    $4, %rax
    cmpq    %r14, %rax
    jg      .L_j_loop1_scalar

    # Load 4 elements from A row
    vmovupd (%r10, %r11, 8), %ymm0
    # Load 4 elements from x
    vmovupd (%r12, %r11, 8), %ymm1
    # Multiply
    vmulpd  %ymm1, %ymm0, %ymm0
    # Horizontal add
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $0x1, %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    # Add to accumulator
    vaddsd  %xmm0, %xmm2, %xmm2
    jmp     .L_j_loop1

.L_j_loop1_scalar:
    # Process remaining 1-3 elements
    subq    $4, %rax
.L_j_loop1_scalar_loop:
    cmpq    %r14, %rax
    jge     .L_j_loop1_end
    vmovsd  (%r10, %rax, 8), %xmm0
    vmulsd  (%r12, %rax, 8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    incq    %rax
    jmp     .L_j_loop1_scalar_loop

.L_j_loop1_end:
    # Store tmp[i]
    vmovsd  %xmm2, (%rbx, %rdi, 8)

    # Second loop: y[j] += A[i*n+j] * tmp[i]
    # Broadcast tmp[i] to ymm register
    vbroadcastsd (%rbx, %rdi, 8), %ymm3
    xorq    %rax, %rax
.L_j_loop2:
    cmpq    %r14, %rax
    jge     .L_j_loop2_end

    leaq    (%rax), %r11
    addq    $4, %rax
    cmpq    %r14, %rax
    jg      .L_j_loop2_scalar

    # Load 4 elements from A row
    vmovupd (%r10, %r11, 8), %ymm0
    # Multiply by tmp[i]
    vmulpd  %ymm3, %ymm0, %ymm0
    # Load 4 elements from y
    vmovupd (%rbp, %r11, 8), %ymm1
    # Add
    vaddpd  %ymm0, %ymm1, %ymm1
    # Store back to y
    vmovupd %ymm1, (%rbp, %r11, 8)
    jmp     .L_j_loop2

.L_j_loop2_scalar:
    subq    $4, %rax
.L_j_loop2_scalar_loop:
    cmpq    %r14, %rax
    jge     .L_j_loop2_end
    vmovsd  (%r10, %rax, 8), %xmm0
    vmulsd  (%rbx, %rdi, 8), %xmm0, %xmm0
    vaddsd  (%rbp, %rax, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp, %rax, 8)
    incq    %rax
    jmp     .L_j_loop2_scalar_loop

.L_j_loop2_end:
    incq    %rdi
    jmp     .L_i_loop

.L_i_end:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size atax, .-atax
