    .globl atax
    .text
    .type atax, @function

atax:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx      # rbx = m
    movq    %rsi, %r12      # r12 = n
    movq    %rdx, %r13      # r13 = A
    movq    %rcx, %r14      # r14 = x
    movq    %r8,  %r15      # r15 = y
    # %r9 = tmp

    # row_stride = n * 8 bytes
    movq    %r12, %rax
    salq    $3, %rax
    movq    %rax, %r10      # r10 = row_stride

    # ===== Step 1: tmp[i] = dot(A row i, x) for i = 0..m-1 =====
    movq    %r13, %r11      # r11 = pointer to current row of A
    xorq    %r8, %r8        # r8 = i = 0

L_step1_loop:
    cmpq    %rbx, %r8
    jge     L_step2

    # AVX dot product of row at r11 with x at r14
    movq    %r14, %rax
    vpxor   %ymm0, %ymm0, %ymm0    # ymm0 = 0 (accumulator)
    movq    %r12, %rcx      # rcx = n (remaining elements)

L_step1_inner:
    cmpq    $4, %rcx
    jl      L_step1_tail

    vmovupd (%r11), %ymm1
    vmovupd (%rax), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %r11
    addq    $32, %rax
    subq    $4, %rcx
    jmp     L_step1_inner

L_step1_tail:
    testq   %rcx, %rcx
    jz      L_step1_horiz

L_step1_tail_loop:
    testq   %rcx, %rcx
    jz      L_step1_horiz
    movsd   (%r11), %xmm1
    movsd   (%rax), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %r11
    addq    $8, %rax
    decq    %rcx
    jmp     L_step1_tail_loop

L_step1_horiz:
    # Horizontal sum of ymm0 = [a, b, c, d] => a+b+c+d
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0       # xmm0 = [a+c, b+d]
    movapd  %xmm0, %xmm1
    unpckhpd %xmm0, %xmm1             # xmm1 = [b+d, b+d]
    addsd   %xmm1, %xmm0              # xmm0[0] = (a+c) + (b+d)
    movsd   %xmm0, (%r9, %r8, 8)

    # r11 is already at start of next row after the dot product loop
    incq    %r8
    jmp     L_step1_loop

    # ===== Step 2: y[j] = dot(A column j, tmp) for j = 0..n-1 =====
L_step2:
    xorq    %r8, %r8        # r8 = j

L_step2_loop:
    leaq    4(%r8), %rax
    cmpq    %r12, %rax
    jge     L_step2_remainder

L_step2_main:
    # Process columns r8, r8+1, r8+2, r8+3
    pxor    %xmm0, %xmm0
    pxor    %xmm1, %xmm1
    pxor    %xmm2, %xmm2
    pxor    %xmm3, %xmm3

    leaq    (%r13, %r8, 8), %rax
    xorq    %rcx, %rcx

L_step2_inner:
    cmpq    %rbx, %rcx
    jge     L_step2_store

    movsd   (%rax), %xmm4
    movsd   8(%rax), %xmm5
    movsd   16(%rax), %xmm6
    movsd   24(%rax), %xmm7

    movsd   (%r9, %rcx, 8), %xmm8

    mulsd   %xmm8, %xmm4
    mulsd   %xmm8, %xmm5
    mulsd   %xmm8, %xmm6
    mulsd   %xmm8, %xmm7
    addsd   %xmm4, %xmm0
    addsd   %xmm5, %xmm1
    addsd   %xmm6, %xmm2
    addsd   %xmm7, %xmm3

    addq    %r10, %rax
    incq    %rcx
    jmp     L_step2_inner

L_step2_store:
    movsd   %xmm0, (%r15, %r8, 8)
    movsd   %xmm1, 8(%r15, %r8, 8)
    movsd   %xmm2, 16(%r15, %r8, 8)
    movsd   %xmm3, 24(%r15, %r8, 8)

    addq    $4, %r8
    jmp     L_step2_loop

L_step2_remainder:
    cmpq    %r12, %r8
    jge     L_epilogue

L_step2_rem_loop:
    pxor    %xmm0, %xmm0
    leaq    (%r13, %r8, 8), %rax
    xorq    %rcx, %rcx

L_step2_rem_inner:
    cmpq    %rbx, %rcx
    jge     L_step2_rem_store
    movsd   (%rax), %xmm1
    movsd   (%r9, %rcx, 8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    addq    %r10, %rax
    incq    %rcx
    jmp     L_step2_rem_inner

L_step2_rem_store:
    movsd   %xmm0, (%r15, %r8, 8)
    incq    %r8
    cmpq    %r12, %r8
    jl      L_step2_rem_loop

L_epilogue:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size atax, .-atax
