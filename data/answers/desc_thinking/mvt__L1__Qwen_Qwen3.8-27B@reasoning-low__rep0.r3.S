.text
.globl mvt
.type mvt, @function
.size mvt, .-mvt

mvt:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    movq    %rdi, %r12      # n
    movq    %rsi, %r13      # x1
    movq    %rdx, %r14      # x2
    movq    %rcx, %r15      # y_1
    movq    %r8,  %rbp      # y_2
    movq    %r9,  %r10      # A

    # ===== PART 1: x1[i] += A[i] · y_1 =====
    xorl    %eax, %eax
.L1_outer:
    cmpq    %r12, %rax
    je      .L1_done

    movq    %rax, %r11
    imulq   %r12, %r11
    leaq    (%r10, %r11, 8), %rbx
    movq    %r15, %rcx

    vxorps  %ymm0, %ymm0, %ymm0
    vxorps  %ymm1, %ymm1, %ymm1

    movq    %r12, %r11
    shrq    $3, %r11
.L1_vec:
    testq   %r11, %r11
    je      .L1_tail
    vmovupd (%rbx), %ymm2
    vmulpd  (%rcx), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd 32(%rbx), %ymm2
    vmulpd  32(%rcx), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $64, %rbx
    addq    $64, %rcx
    decq    %r11
    jmp     .L1_vec

.L1_tail:
    movq    %r12, %r11
    andq    $7, %r11
    cmpq    $4, %r11
    jb      .L1_scalar
    vmovupd (%rbx), %ymm2
    vmulpd  (%rcx), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %rbx
    addq    $32, %rcx
    subq    $4, %r11

.L1_scalar:
    testq   %r11, %r11
    je      .L1_hsum
    vmovsd  (%rcx), %xmm2             # xmm2 = y_1[j]
    vmulsd  (%rbx), %xmm2, %xmm2      # xmm2 = A[i][j] * y_1[j]
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %rbx
    addq    $8, %rcx
    decq    %r11
    jmp     .L1_scalar

.L1_hsum:
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    movhlps %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  (%r13, %rax, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13, %rax, 8)

    incq    %rax
    jmp     .L1_outer
.L1_done:

    # ===== PART 2: x2[c] += A^T[c] · y_2 =====
    xorl    %eax, %eax
.L2_outer:
    movq    %rax, %r11
    addq    $4, %r11
    cmpq    %r12, %r11
    jg      .L2_tail

    movq    %rax, %r11
    salq    $5, %r11
    leaq    (%r10, %r11), %rbx
    movq    %rbp, %rcx
    vxorps  %ymm0, %ymm0, %ymm0
    movq    %r12, %r11

.L2_vec:
    testq   %r11, %r11
    je      .L2_store
    vmovupd (%rbx), %ymm1
    vmovsd  (%rcx), %xmm2
    vbroadcastsd %xmm2, %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    leaq    (%rbx, %r12, 8), %rbx
    addq    $8, %rcx
    decq    %r11
    jmp     .L2_vec

.L2_store:
    leaq    (%r14, %rax, 8), %rbx
    vmovupd (%rbx), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rbx)

    addq    $4, %rax
    jmp     .L2_outer

.L2_tail:
    cmpq    %r12, %rax
    jge     .L2_done
.L2_tail_col:
    leaq    (%r10, %rax, 8), %rbx
    movq    %rbp, %rcx
    vxorps  %xmm0, %xmm0, %xmm0
    movq    %r12, %r11

.L2_tail_inner:
    testq   %r11, %r11
    je      .L2_tail_store
    vmovsd  (%rcx), %xmm1
    vmulsd  (%rbx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    leaq    (%rbx, %r12, 8), %rbx
    addq    $8, %rcx
    decq    %r11
    jmp     .L2_tail_inner

.L2_tail_store:
    vaddsd  (%r14, %rax, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r14, %rax, 8)

    addq    $1, %rax
    jmp     .L2_tail

.L2_done:
    vzeroupper
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
