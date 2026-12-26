    .text
    .globl  mvt
    .type   mvt, @function
# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
mvt:
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15
    shlq    $3, %r15                # r15 = row stride in bytes (n*8)

    # ---------------- Part 1: x1[i] += sum_j A[i][j]*y1[j] ----------------
    xorq    %r10, %r10              # i = 0
    movq    %r9, %r11               # r11 = &A[i*n]
.Lp1_block:
    leaq    4(%r10), %rax
    cmpq    %rdi, %rax
    jg      .Lp1_tail
    vmovsd  (%rsi,%r10,8), %xmm0
    vmovsd  8(%rsi,%r10,8), %xmm1
    vmovsd  16(%rsi,%r10,8), %xmm2
    vmovsd  24(%rsi,%r10,8), %xmm3
    leaq    (%r11,%r15), %r12
    leaq    (%r12,%r15), %r13
    leaq    (%r13,%r15), %r14
    xorq    %rax, %rax
.Lp1_inner4:
    vmovsd  (%rcx,%rax,8), %xmm4
    vmulsd  (%r11,%rax,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    vmulsd  (%r12,%rax,8), %xmm4, %xmm6
    vaddsd  %xmm6, %xmm1, %xmm1
    vmulsd  (%r13,%rax,8), %xmm4, %xmm7
    vaddsd  %xmm7, %xmm2, %xmm2
    vmulsd  (%r14,%rax,8), %xmm4, %xmm8
    vaddsd  %xmm8, %xmm3, %xmm3
    incq    %rax
    cmpq    %rdi, %rax
    jne     .Lp1_inner4
    vmovsd  %xmm0, (%rsi,%r10,8)
    vmovsd  %xmm1, 8(%rsi,%r10,8)
    vmovsd  %xmm2, 16(%rsi,%r10,8)
    vmovsd  %xmm3, 24(%rsi,%r10,8)
    leaq    (%r14,%r15), %r11
    addq    $4, %r10
    jmp     .Lp1_block

.Lp1_tail:
    cmpq    %rdi, %r10
    jge     .Lp2_start
    vmovsd  (%rsi,%r10,8), %xmm0
    xorq    %rax, %rax
.Lp1_inner1:
    vmovsd  (%rcx,%rax,8), %xmm4
    vmulsd  (%r11,%rax,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    incq    %rax
    cmpq    %rdi, %rax
    jne     .Lp1_inner1
    vmovsd  %xmm0, (%rsi,%r10,8)
    addq    %r15, %r11
    incq    %r10
    jmp     .Lp1_tail

    # ---------------- Part 2: x2[i] += sum_j A[j][i]*y2[j] ----------------
.Lp2_start:
    xorq    %r10, %r10              # i = 0
.Lp2_block16:
    leaq    16(%r10), %rax
    cmpq    %rdi, %rax
    jg      .Lp2_block4
    vmovupd (%rdx,%r10,8), %ymm0
    vmovupd 32(%rdx,%r10,8), %ymm1
    vmovupd 64(%rdx,%r10,8), %ymm2
    vmovupd 96(%rdx,%r10,8), %ymm3
    leaq    (%r9,%r10,8), %r11      # &A[0*n + i]
    xorq    %rax, %rax
.Lp2_inner16:
    vbroadcastsd (%r8,%rax,8), %ymm4
    vmulpd  (%r11), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  32(%r11), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1
    vmulpd  64(%r11), %ymm4, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2
    vmulpd  96(%r11), %ymm4, %ymm8
    vaddpd  %ymm8, %ymm3, %ymm3
    addq    %r15, %r11
    incq    %rax
    cmpq    %rdi, %rax
    jne     .Lp2_inner16
    vmovupd %ymm0, (%rdx,%r10,8)
    vmovupd %ymm1, 32(%rdx,%r10,8)
    vmovupd %ymm2, 64(%rdx,%r10,8)
    vmovupd %ymm3, 96(%rdx,%r10,8)
    addq    $16, %r10
    jmp     .Lp2_block16

.Lp2_block4:
    leaq    4(%r10), %rax
    cmpq    %rdi, %rax
    jg      .Lp2_tail
    vmovupd (%rdx,%r10,8), %ymm0
    leaq    (%r9,%r10,8), %r11
    xorq    %rax, %rax
.Lp2_inner4:
    vbroadcastsd (%r8,%rax,8), %ymm4
    vmulpd  (%r11), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    addq    %r15, %r11
    incq    %rax
    cmpq    %rdi, %rax
    jne     .Lp2_inner4
    vmovupd %ymm0, (%rdx,%r10,8)
    addq    $4, %r10
    jmp     .Lp2_block4

.Lp2_tail:
    cmpq    %rdi, %r10
    jge     .Ldone
    vmovsd  (%rdx,%r10,8), %xmm0
    leaq    (%r9,%r10,8), %r11
    xorq    %rax, %rax
.Lp2_inner1:
    vmovsd  (%r8,%rax,8), %xmm4
    vmulsd  (%r11), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    addq    %r15, %r11
    incq    %rax
    cmpq    %rdi, %rax
    jne     .Lp2_inner1
    vmovsd  %xmm0, (%rdx,%r10,8)
    incq    %r10
    jmp     .Lp2_tail

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret
    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
