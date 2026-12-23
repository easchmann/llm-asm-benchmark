.text
.globl gemver
.type gemver, @function

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    vmovsd  %xmm0, 0(%rsp)          # alpha
    vmovsd  %xmm1, 8(%rsp)          # beta

    movq    %rdi, %r12              # r12 = n
    movq    %rsi, %r13              # r13 = A
    movq    %rdx, %r14              # r14 = u1
    movq    %rcx, %r15              # r15 = v1
    # r8 = u2, r9 = v2

    # Part 1: A[i,j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorq    %r11, %r11              # i = 0

.L_rowsA:
    cmpq    %r12, %r11
    jge     .L_doneA

    vmovsd  (%r14,%r11,8), %xmm8
    vmovsd  (%r8,%r11,8), %xmm9
    vbroadcastsd %xmm8, %ymm8
    vbroadcastsd %xmm9, %ymm9

    movq    %r12, %rax
    imulq   %r11, %rax              # rax = i*n
    leaq    (%r13,%rax,8), %rbx     # rbx = row ptr

    movq    %r12, %rax
    andq    $-4, %rax               # rax = (n & ~3)

    xorq    %rcx, %rcx               # j = 0
    testq   %rax, %rax
    jz      .L_tailA

.L_vecA:
    cmpq    %rax, %rcx
    jge     .L_tailA

    vmovupd (%rbx,%rcx,8), %ymm0
    vmovupd (%r15,%rcx,8), %ymm1
    vmovupd (%r9,%rcx,8), %ymm2

    vfmadd231pd %ymm1, %ymm8, %ymm0
    vfmadd231pd %ymm2, %ymm9, %ymm0

    vmovupd %ymm0, (%rbx,%rcx,8)

    addq    $4, %rcx
    jmp     .L_vecA

.L_tailA:
    cmpq    %r12, %rcx
    jge     .L_rowAdone

    vmovsd  (%rbx,%rcx,8), %xmm0
    vmovsd  (%r15,%rcx,8), %xmm1
    vmovsd  (%r9,%rcx,8), %xmm2

    vfmadd231sd (%r14,%r11,8), %xmm1, %xmm0
    vfmadd231sd (%r8,%r11,8), %xmm2, %xmm0

    vmovsd  %xmm0, (%rbx,%rcx,8)
    incq    %rcx
    jmp     .L_tailA

.L_rowAdone:
    incq    %r11
    jmp     .L_rowsA

.L_doneA:
    vzeroupper

    # reload pointers
    movq    16(%rbp), %rsi          # w
    movq    24(%rbp), %rbx          # x
    movq    32(%rbp), %rcx          # y
    movq    40(%rbp), %r15          # z

    # x += z
    movq    %r12, %rax
    andq    $-4, %rax
    xorq    %rdx, %rdx
    testq   %rax, %rax
    jz      .L_xzTail

.L_xzVec:
    cmpq    %rax, %rdx
    jge     .L_xzTail
    vmovupd (%rbx,%rdx,8), %ymm0
    vmovupd (%r15,%rdx,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx,%rdx,8)
    addq    $4, %rdx
    jmp     .L_xzVec

.L_xzTail:
    cmpq    %r12, %rdx
    jge     .L_xzDone
    vmovsd  (%rbx,%rdx,8), %xmm0
    vaddsd  (%r15,%rdx,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%rdx,8)
    incq    %rdx
    jmp     .L_xzTail

.L_xzDone:
    # x += beta * A^T * y  (accumulate row by row)
    vmovsd  8(%rsp), %xmm10         # beta

    xorq    %r11, %r11              # k = 0 (row)

.L_AyRows:
    cmpq    %r12, %r11
    jge     .L_AyDone

    vmovsd  (%rcx,%r11,8), %xmm0
    vmulsd  %xmm10, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm0

    movq    %r12, %rax
    imulq   %r11, %rax
    leaq    (%r13,%rax,8), %r9      # row ptr

    movq    %r12, %rax
    andq    $-4, %rax
    xorq    %rdx, %rdx
    testq   %rax, %rax
    jz      .L_AyTail

.L_AyVec:
    cmpq    %rax, %rdx
    jge     .L_AyTail
    vmovupd (%r9,%rdx,8), %ymm1
    vmovupd (%rbx,%rdx,8), %ymm2
    vfmadd231pd %ymm1, %ymm0, %ymm2
    vmovupd %ymm2, (%rbx,%rdx,8)
    addq    $4, %rdx
    jmp     .L_AyVec

.L_AyTail:
    cmpq    %r12, %rdx
    jge     .L_AyRow
    vmovsd  (%r9,%rdx,8), %xmm1
    vmovsd  (%rbx,%rdx,8), %xmm2
    vfmadd231sd %xmm1, %xmm0, %xmm2
    vmovsd  %xmm2, (%rbx,%rdx,8)
    incq    %rdx
    jmp     .L_AyTail

.L_AyRow:
    incq    %r11
    jmp     .L_AyRows

.L_AyDone:
    vzeroupper

    # w += alpha * A * x
    vmovsd  0(%rsp), %xmm10         # alpha

    xorq    %r11, %r11              # i = 0

.L_wRows:
    cmpq    %r12, %r11
    jge     .L_endW

    movq    %r12, %rax
    imulq   %r11, %rax
    leaq    (%r13,%rax,8), %r9      # row ptr

    vxorpd  %ymm1, %ymm1, %ymm1

    movq    %r12, %rax
    andq    $-4, %rax
    xorq    %rdx, %rdx
    testq   %rax, %rax
    jz      .L_wTail

.L_wVec:
    cmpq    %rax, %rdx
    jge     .L_wTail
    vmovupd (%r9,%rdx,8), %ymm0
    vmovupd (%rbx,%rdx,8), %ymm2
    vmulpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1
    addq    $4, %rdx
    jmp     .L_wVec

.L_wTail:
    cmpq    %r12, %rdx
    jge     .L_wReduce
    vmovsd  (%r9,%rdx,8), %xmm3
    vmovsd  (%rbx,%rdx,8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    incq    %rdx
    jmp     .L_wTail

.L_wReduce:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

    vmulsd  %xmm10, %xmm1, %xmm1

    vmovsd  (%rsi,%r11,8), %xmm4
    vaddsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi,%r11,8)

    incq    %r11
    jmp     .L_wRows

.L_endW:
    vzeroupper

    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver
