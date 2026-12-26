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
    movupd  %xmm0, (%rbp, %rax, 8)
    addq    $2, %rax
    cmpq    %r14, %rax
    jl      .L_y_init
.L_y_done:

    # Main loop over i = 0..m-1
    xorq    %rdi, %rdi       # i = 0
.L_i_loop:
    cmpq    %r15, %rdi
    jge     .L_i_end

    # tmp[i] = 0; compute dot product of row i with x
    pxor    %xmm1, %xmm1     # accumulator for tmp[i]
    xorq    %rax, %rax       # j = 0
    leaq    (%r13, %rdi, 8), %r10  # base of row i (A + i*n)
    imulq   %r14, %r10       # r10 = A + i*n*8 (byte offset)
    # Actually compute row base correctly:
    # A is double*, so A[i*n + j] is at A + (i*n + j)*8
    # r13 = A, rdi = i, r14 = n
    movq    %rdi, %r11
    imulq   %r14, %r11       # r11 = i * n
    leaq    (%r13, %r11, 8), %r10  # r10 = &A[i*n]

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
    # Extract and accumulate
    vmovq   %xmm0, %r11
    vmovq   %xmm1, %r11     # dummy to use vextractf128? Actually vhaddpd leaves sum in low 64 bits of each 128-bit lane
    # Better: vhaddpd then extract low 64 bits
    vextractf128 $1, %ymm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2   # accumulate in xmm2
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
