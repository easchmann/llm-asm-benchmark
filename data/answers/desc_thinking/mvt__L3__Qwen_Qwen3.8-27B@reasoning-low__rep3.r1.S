    .globl mvt
    .type mvt, @function

mvt:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments (System V AMD64 ABI):
    # %rdi = n, %rsi = x1, %rdx = x2, %rcx = y_1, %r8 = y_2, %r9 = A
    movq    %rsi, %r12
    movq    %rdx, %r13
    movq    %rcx, %r14
    movq    %r8,  %r15
    movq    %r9,  %rbx
    movq    %rdi, %r10
    leaq    (, %rdi, 8), %rbp    # rbp = n*8 (row stride in bytes)

    # ============ Part 1: x1[i] += (A * y_1)[i] ============
    movq    %r10, %rax
    movq    %rbx, %rcx

.Lp1_outer:
    testq   %rax, %rax
    jz      .Lp1_done

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm5, %ymm5, %ymm5

    movq    %rcx, %r8
    movq    %r14, %r9
    movq    %r10, %rdx
    shrl    $5, %rdx              # rdx = n / 32

.Lp1_main:
    testq   %rdx, %rdx
    jz      .Lp1_tail

    vmulpd  (%r8), (%r9), %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  32(%r8), 32(%r9), %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    vmulpd  64(%r8), 64(%r9), %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vmulpd  96(%r8), 96(%r9), %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    addq    $128, %r8
    addq    $128, %r9
    decq    %rdx
    jmp     .Lp1_main

.Lp1_tail:
    movq    %r10, %rdx
    andl    $31, %edx

.Lp1_tail_loop:
    testl   %edx, %edx
    jz      .Lp1_tail_done
    vmulsd  (%r8), %r9, %xmm4
    vaddsd  %xmm4, %xmm5, %xmm5
    addq    $8, %r8
    addq    $8, %r9
    decl    %edx
    jmp     .Lp1_tail_loop

.Lp1_tail_done:
    # Horizontal reduction
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vshufpd $1, %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm5, %xmm0, %xmm0

    # x1[i] += result
    vaddsd  %xmm0, (%r12), %xmm4
    movsd   %xmm4, (%r12)

    # Advance
    addq    $8, %r12
    addq    %rbp, %rcx
    decq    %rax
    jmp     .Lp1_outer

.Lp1_done:

    # ============ Part 2: x2[i] += (A^T * y_2)[i] ============
    movq    %r10, %rax
    movq    %rbx, %rcx

.Lp2_outer:
    testq   %rax, %rax
    jz      .Lp2_done

    movsd   (%r15), %xmm4
    vbroadcastsd %xmm4, %ymm4

    movq    %rcx, %r8
    movq    %r13, %r9
    movq    %r10, %r11
    shrl    $3, %r11              # r11 = n / 8

.Lp2_main:
    testq   %r11, %r11
    jz      .Lp2_tail

    vmulpd  %ymm4, (%r8), %ymm5
    vaddpd  %ymm5, (%r9), %ymm5
    movupd  %ymm5, (%r9)

    addq    $64, %r8
    addq    $64, %r9
    decq    %r11
    jmp     .Lp2_main

.Lp2_tail:
    movq    %r10, %r11
    andl    $7, %r11d

.Lp2_tail_loop:
    testl   %r11d, %r11d
    jz      .Lp2_tail_done
    vmulsd  %xmm4, (%r8), %xmm5
    vaddsd  %xmm5, (%r9), %xmm5
    movsd   %xmm5, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    decl    %r11d
    jmp     .Lp2_tail_loop

.Lp2_tail_done:
    addq    %rbp, %rcx
    addq    $8, %r15
    decq    %rax
    jmp     .Lp2_outer

.Lp2_done:

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mvt, .-mvt
