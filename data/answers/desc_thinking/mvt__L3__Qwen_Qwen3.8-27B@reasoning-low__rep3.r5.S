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
    movq    %rdi, %rbp
    movq    %rsi, %r12
    movq    %rdx, %r13
    movq    %rcx, %r14
    movq    %r8,  %r15
    movq    %r9,  %rbx
    leaq    (, %rbp, 8), %r11

    # ============ Part 1: x1[i] += (A * y_1)[i] ============
    movq    %rbp, %rax
    movq    %rbx, %rcx

.Lp1_outer:
    testq   %rax, %rax
    jz      .Lp1_done

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %xmm5, %xmm5, %xmm5

    movq    %rcx, %r8
    movq    %r14, %r9
    movq    %rbp, %rdx
    shrq    $2, %rdx

.Lp1_main:
    testq   %rdx, %rdx
    jz      .Lp1_tail

    vmovupd (%r8), %ymm4
    vmulpd  (%r9), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%r8), %ymm4
    vmulpd  32(%r9), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    vmovupd 64(%r8), %ymm4
    vmulpd  64(%r9), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    vmovupd 96(%r8), %ymm4
    vmulpd  96(%r9), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    addq    $128, %r8
    addq    $128, %r9
    decq    %rdx
    jmp     .Lp1_main

.Lp1_tail:
    movq    %rbp, %rdx
    andl    $3, %edx

.Lp1_tail_loop:
    testl   %edx, %edx
    jz      .Lp1_tail_done

    vmovsd  (%r8), %xmm4
    vmulsd  (%r9), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm5, %xmm5
    addq    $8, %r8
    addq    $8, %r9
    decl    %edx
    jmp     .Lp1_tail_loop

.Lp1_tail_done:
    # Horizontal reduction: 4 YMM accumulators -> 1 scalar
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $5, %xmm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm5, %xmm0, %xmm0

    # x1[i] += result
    vmovsd  (%r12), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r12)

    # Advance to next row
    addq    $8, %r12
    addq    %r11, %rcx
    decq    %rax
    jmp     .Lp1_outer

.Lp1_done:

    # ============ Part 2: x2[j] += (A^T * y_2)[j] ============
    movq    %rbp, %rax
    movq    %rbx, %rcx
    movq    %r15, %r9

.Lp2_outer:
    testq   %rax, %rax
    jz      .Lp2_done

    # Load and broadcast y_2[i]
    vmovsd  (%r9), %xmm4
    vbroadcastsd %xmm4, %ymm4

    movq    %rcx, %r8
    movq    %r13, %r10
    movq    %rbp, %rdx
    shrq    $2, %rdx

.Lp2_main:
    testq   %rdx, %rdx
    jz      .Lp2_tail

    vmovupd (%r8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  (%r10), %ymm5, %ymm5
    vmovupd %ymm5, (%r10)

    vmovupd 32(%r8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  32(%r10), %ymm5, %ymm5
    vmovupd %ymm5, 32(%r10)

    vmovupd 64(%r8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  64(%r10), %ymm5, %ymm5
    vmovupd %ymm5, 64(%r10)

    vmovupd 96(%r8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  96(%r10), %ymm5, %ymm5
    vmovupd %ymm5, 96(%r10)

    addq    $128, %r8
    addq    $128, %r10
    decq    %rdx
    jmp     .Lp2_main

.Lp2_tail:
    movq    %rbp, %rdx
    andl    $3, %edx

.Lp2_tail_loop:
    testl   %edx, %edx
    jz      .Lp2_tail_done

    vmovsd  (%r8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  (%r10), %xmm5, %xmm5
    vmovsd  %xmm5, (%r10)
    addq    $8, %r8
    addq    $8, %r10
    decl    %edx
    jmp     .Lp2_tail_loop

.Lp2_tail_done:
    addq    %r11, %rcx
    addq    $8, %r9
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
