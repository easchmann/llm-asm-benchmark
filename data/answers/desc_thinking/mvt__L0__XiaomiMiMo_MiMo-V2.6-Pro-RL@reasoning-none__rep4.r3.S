    .text
    .globl mvt
    .type mvt, @function
mvt:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15                  # r15 = n

    # Block 1: x1[i] += sum_j A[i*n + j] * y_1[j]
    xorq    %rax, %rax                  # i = 0
outer1_loop:
    cmpq    %r15, %rax
    jge     block2_init

    movq    %rax, %r11
    imulq   %r15, %r11
    leaq    (%r9, %r11, 8), %r11        # r11 = &A[i*n]

    leaq    (%rsi, %rax, 8), %r10       # r10 = &x1[i]
    vmovsd  (%r10), %xmm0               # xmm0 = x1[i]

    xorq    %r12, %r12                  # j = 0

    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %xmm4, %xmm4, %xmm4

    movq    %r15, %r13
    andq    $-4, %r13                   # r13 = n rounded down to multiple of 4

.Lblock1_vec_loop:
    cmpq    %r13, %r12
    jge     .Lblock1_scalar_loop

    vmovupd (%r11, %r12, 8), %ymm1
    vmovupd (%rcx, %r12, 8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $4, %r12
    jmp     .Lblock1_vec_loop

.Lblock1_scalar_loop:
    cmpq    %r15, %r12
    jge     .Lblock1_horiz_sum

    vmovsd  (%r11, %r12, 8), %xmm1
    vmovsd  (%rcx, %r12, 8), %xmm3
    vmulsd  %xmm3, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm4, %xmm4

    addq    $1, %r12
    jmp     .Lblock1_scalar_loop

.Lblock1_horiz_sum:
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm5, %xmm5
    vaddsd  %xmm2, %xmm5, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    vmovsd  %xmm0, (%r10)

    addq    $1, %rax
    jmp     outer1_loop

    # Block 2: x2[i] += sum_j A[j*n + i] * y_2[j]
block2_init:
    xorq    %rax, %rax
outer2_loop:
    cmpq    %r15, %rax
    jge     done

    leaq    (%rdx, %rax, 8), %r10
    vmovsd  (%r10), %xmm0

    xorq    %r12, %r12
.Lblock2_scalar_loop:
    cmpq    %r15, %r12
    jge     .Lblock2_finish

    movq    %r12, %r11
    imulq   %r15, %r11
    addq    %rax, %r11
    leaq    (%r9, %r11, 8), %r11

    vmovsd  (%r11), %xmm1
    vmovsd  (%r8, %r12, 8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $1, %r12
    jmp     .Lblock2_scalar_loop

.Lblock2_finish:
    vmovsd  %xmm0, (%r10)
    addq    $1, %rax
    jmp     outer2_loop

done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret
    .size mvt, .-mvt
