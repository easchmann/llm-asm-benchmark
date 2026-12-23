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

    # ===== PART 1: x1[i] += dot(A[i], y_1) for i = 0..n-1 =====
    xorl    %eax, %eax
.L1_outer:
    cmpq    %r12, %rax
    je      .L1_done

    # rbx = &A[i*n], rcx = y_1
    movq    %rax, %r11
    imulq   %r12, %r11
    leaq    (%r10, %r11, 8), %rbx
    movq    %r15, %rcx

    vxorps  %ymm0, %ymm0, %ymm0

    # Vector loop: 4 doubles per iteration
    movq    %r12, %r11
    shrq    $2, %r11
.L1_vec:
    testq   %r11, %r11
    je      .L1_tail
    vmovupd (%rbx), %ymm1
    vmulpd  (%rcx), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rbx
    addq    $32, %rcx
    decq    %r11
    jmp     .L1_vec

    # Scalar tail: remaining 0-3 elements
.L1_tail:
    movq    %r12, %r11
    andq    $3, %r11
.L1_scalar:
    testq   %r11, %r11
    je      .L1_hsum
    vmovsd  (%rcx), %xmm1
    vmulsd  (%rbx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rbx
    addq    $8, %rcx
    decq    %r11
    jmp     .L1_scalar

    # Horizontal sum of 4 doubles in ymm0
.L1_hsum:
    vextractf128 $1, %ymm0, %xmm1    # xmm1 = [c, d]
    vaddpd  %xmm1, %xmm0, %xmm0      # xmm0 = [a+c, b+d]
    movhlps %xmm0, %xmm1             # xmm1[0] = b+d
    vaddsd  %xmm1, %xmm0, %xmm0      # xmm0[0] = a+b+c+d

    # x1[i] += sum
    vaddsd  (%r13, %rax, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13, %rax, 8)

    incq    %rax
    jmp     .L1_outer
.L1_done:

    # ===== PART 2: x2[c] += dot(A^T[c], y_2) for c = 0..n-1 =====
    # x2[c] += sum_j A[j][c] * y_2[j]
    xorl    %eax, %eax
.L2_outer:
    cmpq    %r12, %rax
    jge     .L2_done

    # &A[0][c] = A + c*8
    leaq    (%r10, %rax, 8), %rbx
    movq    %rbp, %rcx

    vxorps  %xmm0, %xmm0, %xmm0
    movq    %r12, %r11

.L2_inner:
    testq   %r11, %r11
    je      .L2_store
    vmovsd  (%rbx), %xmm1
    vmulsd  (%rcx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    leaq    (%rbx, %r12, 8), %rbx
    addq    $8, %rcx
    decq    %r11
    jmp     .L2_inner

.L2_store:
    vaddsd  (%r14, %rax, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r14, %rax, 8)

    incq    %rax
    jmp     .L2_outer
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
