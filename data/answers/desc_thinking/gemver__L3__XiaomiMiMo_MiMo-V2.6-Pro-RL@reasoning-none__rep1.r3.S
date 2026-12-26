.text
.globl gemver
.type gemver, @function

# void gemver(long n, double alpha, double beta,
#             double *A, const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# SysV args: rdi=n, xmm0=alpha, xmm1=beta,
#   rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
# Stack args: 8(%rsp)=w, 16(%rsp)=x, 24(%rsp)=y, 32(%rsp)=z on entry.

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $24, %rsp

    vmovsd  %xmm0, 0(%rsp)          # alpha
    vmovsd  %xmm1, 8(%rsp)          # beta

    movq    %rdi, %r12              # n
    movq    %rsi, %r13              # A
    movq    %rdx, %r14              # u1
    movq    %rcx, %r15              # v1
    # r8=u2, r9=v2

    # Stack args via rbp: w@16, x@24, y@32, z@40

    # ===== A[i,j] += u1[i]*v1[j] + u2[i]*v2[j] =====
    xorq    %r11, %r11

.L_rowsA:
    cmpq    %r12, %r11
    jge     .L_doneA

    vmovsd  (%r14,%r11,8), %xmm8
    vmovsd  (%r8,%r11,8), %xmm9
    vbroadcastsd %xmm8, %ymm8
    vbroadcastsd %xmm9, %ymm9

    movq    %r12, %rax
    imulq   %r11, %rax
    leaq    (%r13,%rax,8), %rax

    movq    %r12, %rdx
    andq    $-4, %rdx

    xorq    %rdi, %rdi
    testq   %rdx, %rdx
    jz      .L_tailA

.L_vecA:
    cmpq    %rdx, %rdi
    jge     .L_tailA

    vmovupd (%rax,%rdi,8), %ymm0
    vmovupd (%r15,%rdi,8), %ymm1
    vmovupd (%r9,%rdi,8), %ymm2

    vfmadd231pd %ymm1, %ymm8, %ymm0
    vfmadd231pd %ymm2, %ymm9, %ymm0

    vmovupd %ymm0, (%rax,%rdi,8)

    addq    $4, %rdi
    jmp     .L_vecA

.L_tailA:
    cmpq    %r12, %rdi
    jge     .L_rowAdone

    vmovsd  (%rax,%rdi,8), %xmm0
    vmovsd  (%r15,%rdi,8), %xmm1
    vmovsd  (%r9,%rdi,8), %xmm2

    vmovsd  (%r14,%r11,8), %xmm3
    vmovsd  (%r8,%r11,8), %xmm4
    vmulsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax,%rdi,8)

    incq    %rdi
    jmp     .L_tailA

.L_rowAdone:
    incq    %r11
    jmp     .L_rowsA

.L_doneA:
    vzeroupper

    movq    16(%rbp), %rsi          # w
    movq    24(%rbp), %rbx          # x
    movq    32(%rbp), %rcx          # y
    movq    40(%rbp), %r10          # z

    # ===== x += z =====
    movq    %r12, %rdx
    andq    $-4, %rdx
    xorq    %rdi, %rdi
    testq   %rdx, %rdx
    jz      .L_xzTail

.L_xzVec:
    cmpq    %rdx, %rdi
    jge     .L_xzTail
    vmovupd (%rbx,%rdi,8), %ymm0
    vmovupd (%r10,%rdi,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx,%rdi,8)
    addq    $4, %rdi
    jmp     .L_xzVec

.L_xzTail:
    cmpq    %r12, %rdi
    jge     .L_xzDone
    vmovsd  (%rbx,%rdi,8), %xmm0
    vaddsd  (%r10,%rdi,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%rdi,8)
    incq    %rdi
    jmp     .L_xzTail

.L_xzDone:

    # ===== x += beta * A^T * y =====
    # for k: x += (beta*y[k]) * A[k,:]
    vmovsd  8(%rsp), %xmm10         # beta

    xorq    %r11, %r11

.L_AyRows:
    cmpq    %r12, %r11
    jge     .L_AyDone

    vmovsd  (%rcx,%r11,8), %xmm0
    vmulsd  %xmm10, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm0

    movq    %r12, %rax
    imulq   %r11, %rax
    leaq    (%r13,%rax,8), %rax

    movq    %r12, %rdx
    andq    $-4, %rdx
    xorq    %rdi, %rdi
    testq   %rdx, %rdx
    jz      .L_AyTail

.L_AyVec:
    cmpq    %rdx, %rdi
    jge     .L_AyTail
    vmovupd (%rax,%rdi,8), %ymm1
    vmovupd (%rbx,%rdi,8), %ymm2
    vfmadd231pd %ymm1, %ymm0, %ymm2
    vmovupd %ymm2, (%rbx,%rdi,8)
    addq    $4, %rdi
    jmp     .L_AyVec

.L_AyTail:
    cmpq    %r12, %rdi
    jge     .L_AyRow
    vmovsd  (%rax,%rdi,8), %xmm1
    vmovsd  (%rbx,%rdi,8), %xmm2
    vfmadd231sd %xmm1, %xmm0, %xmm2
    vmovsd  %xmm2, (%rbx,%rdi,8)
    incq    %rdi
    jmp     .L_AyTail

.L_AyRow:
    incq    %r11
    jmp     .L_AyRows

.L_AyDone:
    vzeroupper

    # ===== w += alpha * A * x =====
    vmovsd  0(%rsp), %xmm10         # alpha

    xorq    %r11, %r11

.L_wRows:
    cmpq    %r12, %r11
    jge     .L_endW

    movq    %r12, %rax
    imulq   %r11, %rax
    leaq    (%r13,%rax,8), %rax

    vxorpd  %ymm1, %ymm1, %ymm1

    movq    %r12, %rdx
    andq    $-4, %rdx
    xorq    %rdi, %rdi
    testq   %rdx, %rdx
    jz      .L_wTailInit

.L_wVec:
    cmpq    %rdx, %rdi
    jge     .L_wTailInit
    vmovupd (%rax,%rdi,8), %ymm0
    vmovupd (%rbx,%rdi,8), %ymm2
    vmulpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1
    addq    $4, %rdi
    jmp     .L_wVec

.L_wTailInit:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovapd %xmm1, %xmm6            # xmm6[0] = partial sum (scalar)

.L_wTail:
    cmpq    %r12, %rdi
    jge     .L_wReduce
    vmovsd  (%rax,%rdi,8), %xmm3
    vmovsd  (%rbx,%rdi,8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm6, %xmm6
    incq    %rdi
    jmp     .L_wTail

.L_wReduce:
    vmulsd  %xmm10, %xmm6, %xmm6
    vmovsd  (%rsi,%r11,8), %xmm4
    vaddsd  %xmm6, %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi,%r11,8)

    incq    %r11
    jmp     .L_wRows

.L_endW:
    vzeroupper

    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver
