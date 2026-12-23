    .text
    .globl mvt
    .type mvt, @function
# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A
mvt:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    leaq    0(,%rdi,8), %r10        # row bytes
    leaq    (%r10,%r10,2), %r12     # 3*row bytes
    movq    %rdi, %r13
    andq    $-4, %r13               # n & ~3
    xorq    %r11, %r11              # i
    movq    %r9, %r14               # &A[i][0]

# ---------------- Part 1: x1 += A * y1 ----------------
.Lrow8:
    leaq    8(%r11), %rax
    cmpq    %rdi, %rax
    jg      .Lrow1
    vmovupd (%rsi,%r11,8), %ymm14
    vmovupd 32(%rsi,%r11,8), %ymm15
    movq    %r14, %rax
    leaq    (%r14,%r10,4), %rbx
    xorq    %r15, %r15              # j
.Lj4:
    cmpq    %r13, %r15
    jge     .Lj4done
    vbroadcastsd   (%rcx,%r15,8), %ymm8
    vbroadcastsd  8(%rcx,%r15,8), %ymm9
    vbroadcastsd 16(%rcx,%r15,8), %ymm10
    vbroadcastsd 24(%rcx,%r15,8), %ymm11

    # group A: rows i..i+3
    vmovupd (%rax), %ymm0
    vmovupd (%rax,%r10), %ymm1
    vmovupd (%rax,%r10,2), %ymm2
    vmovupd (%rax,%r12), %ymm3
    vunpcklpd %ymm1, %ymm0, %ymm4
    vunpckhpd %ymm1, %ymm0, %ymm5
    vunpcklpd %ymm3, %ymm2, %ymm6
    vunpckhpd %ymm3, %ymm2, %ymm7
    vperm2f128 $0x20, %ymm6, %ymm4, %ymm0
    vperm2f128 $0x20, %ymm7, %ymm5, %ymm1
    vperm2f128 $0x31, %ymm6, %ymm4, %ymm2
    vperm2f128 $0x31, %ymm7, %ymm5, %ymm3
    vmulpd  %ymm8, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm14, %ymm14
    vmulpd  %ymm9, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm14, %ymm14
    vmulpd  %ymm10, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm14, %ymm14
    vmulpd  %ymm11, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm14, %ymm14

    # group B: rows i+4..i+7
    vmovupd (%rbx), %ymm0
    vmovupd (%rbx,%r10), %ymm1
    vmovupd (%rbx,%r10,2), %ymm2
    vmovupd (%rbx,%r12), %ymm3
    vunpcklpd %ymm1, %ymm0, %ymm4
    vunpckhpd %ymm1, %ymm0, %ymm5
    vunpcklpd %ymm3, %ymm2, %ymm6
    vunpckhpd %ymm3, %ymm2, %ymm7
    vperm2f128 $0x20, %ymm6, %ymm4, %ymm0
    vperm2f128 $0x20, %ymm7, %ymm5, %ymm1
    vperm2f128 $0x31, %ymm6, %ymm4, %ymm2
    vperm2f128 $0x31, %ymm7, %ymm5, %ymm3
    vmulpd  %ymm8, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm15, %ymm15
    vmulpd  %ymm9, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm15, %ymm15
    vmulpd  %ymm10, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm15, %ymm15
    vmulpd  %ymm11, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm15, %ymm15

    addq    $32, %rax
    addq    $32, %rbx
    addq    $4, %r15
    jmp     .Lj4
.Lj4done:
    vmovupd %ymm14, (%rsi,%r11,8)
    vmovupd %ymm15, 32(%rsi,%r11,8)
.Ljr:
    cmpq    %rdi, %r15
    jge     .Ljrdone
    vmovsd  (%rcx,%r15,8), %xmm8
    vmulsd  (%rax), %xmm8, %xmm0
    vaddsd  (%rsi,%r11,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r11,8)
    vmulsd  (%rax,%r10), %xmm8, %xmm0
    vaddsd  8(%rsi,%r11,8), %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rsi,%r11,8)
    vmulsd  (%rax,%r10,2), %xmm8, %xmm0
    vaddsd  16(%rsi,%r11,8), %xmm0, %xmm0
    vmovsd  %xmm0, 16(%rsi,%r11,8)
    vmulsd  (%rax,%r12), %xmm8, %xmm0
    vaddsd  24(%rsi,%r11,8), %xmm0, %xmm0
    vmovsd  %xmm0, 24(%rsi,%r11,8)
    vmulsd  (%rbx), %xmm8, %xmm0
    vaddsd  32(%rsi,%r11,8), %xmm0, %xmm0
    vmovsd  %xmm0, 32(%rsi,%r11,8)
    vmulsd  (%rbx,%r10), %xmm8, %xmm0
    vaddsd  40(%rsi,%r11,8), %xmm0, %xmm0
    vmovsd  %xmm0, 40(%rsi,%r11,8)
    vmulsd  (%rbx,%r10,2), %xmm8, %xmm0
    vaddsd  48(%rsi,%r11,8), %xmm0, %xmm0
    vmovsd  %xmm0, 48(%rsi,%r11,8)
    vmulsd  (%rbx,%r12), %xmm8, %xmm0
    vaddsd  56(%rsi,%r11,8), %xmm0, %xmm0
    vmovsd  %xmm0, 56(%rsi,%r11,8)
    addq    $8, %rax
    addq    $8, %rbx
    incq    %r15
    jmp     .Ljr
.Ljrdone:
    addq    $8, %r11
    leaq    (%r14,%r10,8), %r14
    jmp     .Lrow8

.Lrow1:
    cmpq    %rdi, %r11
    jge     .Lpart2
    vmovsd  (%rsi,%r11,8), %xmm0
    xorq    %r15, %r15
.Lrow1j:
    vmovsd  (%r14,%r15,8), %xmm1
    vmulsd  (%rcx,%r15,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r15
    cmpq    %rdi, %r15
    jl      .Lrow1j
    vmovsd  %xmm0, (%rsi,%r11,8)
    incq    %r11
    addq    %r10, %r14
    jmp     .Lrow1

# ---------------- Part 2: x2 += A^T * y2 ----------------
.Lpart2:
    xorq    %r15, %r15              # j
    movq    %r9, %r14               # &A[j][0]
.Lj2_4:
    leaq    4(%r15), %rax
    cmpq    %rdi, %rax
    jg      .Lj2_1
    vbroadcastsd   (%r8,%r15,8), %ymm8
    vbroadcastsd  8(%r8,%r15,8), %ymm9
    vbroadcastsd 16(%r8,%r15,8), %ymm10
    vbroadcastsd 24(%r8,%r15,8), %ymm11
    leaq    (%r14,%r10), %rbx
    leaq    (%r14,%r10,2), %rbp
    leaq    (%r14,%r12), %r13
    xorq    %r11, %r11
.Li4:
    leaq    4(%r11), %rax
    cmpq    %rdi, %rax
    jg      .Li4s
    vmovupd (%rdx,%r11,8), %ymm0
    vmulpd  (%r14,%r11,8), %ymm8, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  (%rbx,%r11,8), %ymm9, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  (%rbp,%r11,8), %ymm10, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    vmulpd  (%r13,%r11,8), %ymm11, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%r11,8)
    addq    $4, %r11
    jmp     .Li4
.Li4s:
    cmpq    %rdi, %r11
    jge     .Li4done
    vmovsd  (%rdx,%r11,8), %xmm0
    vmulsd  (%r14,%r11,8), %xmm8, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  (%rbx,%r11,8), %xmm9, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  (%rbp,%r11,8), %xmm10, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    vmulsd  (%r13,%r11,8), %xmm11, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%r11,8)
    incq    %r11
    jmp     .Li4s
.Li4done:
    addq    $4, %r15
    leaq    (%r14,%r10,4), %r14
    jmp     .Lj2_4

.Lj2_1:
    cmpq    %rdi, %r15
    jge     .Ldone
    vbroadcastsd (%r8,%r15,8), %ymm8
    xorq    %r11, %r11
.Li1:
    leaq    4(%r11), %rax
    cmpq    %rdi, %rax
    jg      .Li1s
    vmovupd (%rdx,%r11,8), %ymm0
    vmulpd  (%r14,%r11,8), %ymm8, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%r11,8)
    addq    $4, %r11
    jmp     .Li1
.Li1s:
    cmpq    %rdi, %r11
    jge     .Li1done
    vmovsd  (%rdx,%r11,8), %xmm0
    vmulsd  (%r14,%r11,8), %xmm8, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%r11,8)
    incq    %r11
    jmp     .Li1s
.Li1done:
    incq    %r15
    addq    %r10, %r14
    jmp     .Lj2_1

.Ldone:
    vzeroupper
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
