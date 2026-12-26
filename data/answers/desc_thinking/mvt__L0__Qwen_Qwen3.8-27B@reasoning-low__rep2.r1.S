    .text
    .globl mvt
    .type mvt, @function

mvt:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx      # rbx = n
    movq    %rsi, %r12      # r12 = x1
    movq    %rdx, %r13      # r13 = x2
    movq    %rcx, %r14      # r14 = y_1
    movq    %r8,  %r15      # r15 = y_2
    # %r9 = A (caller-saved, kept as base pointer)

    movq    %rbx, %r11
    shrq    $2, %r11        # r11 = n / 4

    # ============================
    # Part 1: x1[i] += sum_j A[i*n+j] * y_1[j]
    # ============================
    xorq    %rdx, %rdx      # i = 0
.Lp1_outer:
    cmpq    %rdx, %rbx
    je      .Lp1_done

    # r8 = &A[i*n]
    movq    %rdx, %rcx
    imulq   %rbx, %rcx
    leaq    (%r9, %rcx, 8), %r8

    movq    %r14, %rdi      # rdi = pointer into y_1

    vxorps  %ymm0, %ymm0, %ymm0

    movq    %r11, %rsi      # rsi = n/4
.Lp1_main:
    testq   %rsi, %rsi
    je      .Lp1_tail
    vmovupd (%r8), %ymm1
    vmovupd (%rdi), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %r8
    addq    $32, %rdi
    decq    %rsi
    jmp     .Lp1_main

.Lp1_tail:
    movq    %rbx, %rcx
    andq    $3, %rcx
.Lp1_tail_loop:
    testq   %rcx, %rcx
    je      .Lp1_reduce
    movsd   (%r8), %xmm1
    movsd   (%rdi), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %r8
    addq    $8, %rdi
    decq    %rcx
    jmp     .Lp1_tail_loop

.Lp1_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd    %xmm1, %xmm0, %xmm0
    vshufpd   $1, %xmm0, %xmm0, %xmm1
    vaddpd    %xmm1, %xmm0, %xmm0

    addsd     (%r12, %rdx, 8), %xmm0
    movsd     %xmm0, (%r12, %rdx, 8)

    incq      %rdx
    jmp     .Lp1_outer

.Lp1_done:
    # ============================
    # Part 2: x2[i] += sum_j A[j*n+i] * y_2[j]
    # ============================
    xorq    %rdx, %rdx      # j = 0
.Lp2_outer:
    cmpq    %rdx, %rbx
    je      .Lp2_done

    vbroadcastsd (%r15, %rdx, 8), %ymm1

    # r8 = &A[j*n]
    movq    %rdx, %rcx
    imulq   %rbx, %rcx
    leaq    (%r9, %rcx, 8), %r8

    movq    %r13, %rdi      # rdi = pointer into x2

    movq    %r11, %rsi      # rsi = n/4
.Lp2_main:
    testq   %rsi, %rsi
    je      .Lp2_tail
    vmovupd (%r8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%rdi), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rdi)
    addq    $32, %r8
    addq    $32, %rdi
    decq    %rsi
    jmp     .Lp2_main

.Lp2_tail:
    movq    %rbx, %rcx
    andq    $3, %rcx
.Lp2_tail_loop:
    testq   %rcx, %rcx
    je      .Lp2_next
    movsd   (%r8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   (%rdi), %xmm2
    movsd   %xmm2, (%rdi)
    addq    $8, %r8
    addq    $8, %rdi
    decq    %rcx
    jmp     .Lp2_tail_loop

.Lp2_next:
    incq    %rdx
    jmp     .Lp2_outer

.Lp2_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size mvt, .-mvt
