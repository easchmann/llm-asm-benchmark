    .text
    .globl mvt
    .type mvt, @function
# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
mvt:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r10
    shlq    $3, %r10                # r10 = row stride in bytes

    # ---------------- Part 1: x1 += A * y_1 ----------------
    movq    %rdi, %rbx
    andq    $-4, %rbx               # rbx = n rounded down to multiple of 4
    xorl    %eax, %eax              # i = 0
    movq    %r9, %r11               # p0 = A

.Lr4:
    cmpq    %rbx, %rax
    jge     .Lr1
    leaq    (%r11,%r10), %r12       # p1
    leaq    (%r12,%r10), %r13       # p2
    leaq    (%r13,%r10), %r14       # p3
    vmovupd (%rsi,%rax,8), %ymm0    # acc = x1[i..i+3]
    xorl    %r15d, %r15d            # j = 0

.Lj4:
    cmpq    %rbx, %r15
    jge     .Ljr
    vmovupd (%r11,%r15,8), %ymm1
    vmovupd (%r12,%r15,8), %ymm2
    vmovupd (%r13,%r15,8), %ymm3
    vmovupd (%r14,%r15,8), %ymm4
    vunpcklpd %ymm2, %ymm1, %ymm5   # r0[0] r1[0] r0[2] r1[2]
    vunpckhpd %ymm2, %ymm1, %ymm6   # r0[1] r1[1] r0[3] r1[3]
    vunpcklpd %ymm4, %ymm3, %ymm7   # r2[0] r3[0] r2[2] r3[2]
    vunpckhpd %ymm4, %ymm3, %ymm8   # r2[1] r3[1] r2[3] r3[3]
    vperm2f128 $0x20, %ymm7, %ymm5, %ymm1   # column j
    vperm2f128 $0x20, %ymm8, %ymm6, %ymm2   # column j+1
    vperm2f128 $0x31, %ymm7, %ymm5, %ymm3   # column j+2
    vperm2f128 $0x31, %ymm8, %ymm6, %ymm4   # column j+3

    vbroadcastsd (%rcx,%r15,8), %ymm9
    vmulpd  %ymm9, %ymm1, %ymm9
    vaddpd  %ymm9, %ymm0, %ymm0
    vbroadcastsd 8(%rcx,%r15,8), %ymm10
    vmulpd  %ymm10, %ymm2, %ymm10
    vaddpd  %ymm10, %ymm0, %ymm0
    vbroadcastsd 16(%rcx,%r15,8), %ymm11
    vmulpd  %ymm11, %ymm3, %ymm11
    vaddpd  %ymm11, %ymm0, %ymm0
    vbroadcastsd 24(%rcx,%r15,8), %ymm12
    vmulpd  %ymm12, %ymm4, %ymm12
    vaddpd  %ymm12, %ymm0, %ymm0

    addq    $4, %r15
    jmp     .Lj4

.Ljr:
    cmpq    %rdi, %r15
    jge     .Lst4
    vmovsd  (%r11,%r15,8), %xmm1
    vmovhpd (%r12,%r15,8), %xmm1, %xmm1
    vmovsd  (%r13,%r15,8), %xmm2
    vmovhpd (%r14,%r15,8), %xmm2, %xmm2
    vinsertf128 $1, %xmm2, %ymm1, %ymm1
    vbroadcastsd (%rcx,%r15,8), %ymm9
    vmulpd  %ymm9, %ymm1, %ymm9
    vaddpd  %ymm9, %ymm0, %ymm0
    incq    %r15
    jmp     .Ljr

.Lst4:
    vmovupd %ymm0, (%rsi,%rax,8)
    addq    $4, %rax
    leaq    (%r14,%r10), %r11       # p0 for next block
    jmp     .Lr4

.Lr1:
    cmpq    %rdi, %rax
    jge     .Lp2
    vmovsd  (%rsi,%rax,8), %xmm0
    xorl    %r15d, %r15d
.Lr1j:
    cmpq    %rdi, %r15
    jge     .Lr1st
    vmovsd  (%r11,%r15,8), %xmm1
    vmulsd  (%rcx,%r15,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r15
    jmp     .Lr1j
.Lr1st:
    vmovsd  %xmm0, (%rsi,%rax,8)
    addq    %r10, %r11
    incq    %rax
    jmp     .Lr1

    # ---------------- Part 2: x2 += A^T * y_2 ----------------
.Lp2:
    xorl    %eax, %eax              # i = 0
    movq    %rdi, %rbx
    andq    $-16, %rbx

.Lc16:
    cmpq    %rbx, %rax
    jge     .Lc4pre
    leaq    (%r9,%rax,8), %r11      # p = &A[0][i]
    vmovupd (%rdx,%rax,8), %ymm0
    vmovupd 32(%rdx,%rax,8), %ymm1
    vmovupd 64(%rdx,%rax,8), %ymm2
    vmovupd 96(%rdx,%rax,8), %ymm3
    xorl    %r15d, %r15d
.Lc16j:
    cmpq    %rdi, %r15
    jge     .Lc16st
    vbroadcastsd (%r8,%r15,8), %ymm4
    vmulpd  (%r11), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  32(%r11), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1
    vmulpd  64(%r11), %ymm4, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2
    vmulpd  96(%r11), %ymm4, %ymm8
    vaddpd  %ymm8, %ymm3, %ymm3
    addq    %r10, %r11
    incq    %r15
    jmp     .Lc16j
.Lc16st:
    vmovupd %ymm0, (%rdx,%rax,8)
    vmovupd %ymm1, 32(%rdx,%rax,8)
    vmovupd %ymm2, 64(%rdx,%rax,8)
    vmovupd %ymm3, 96(%rdx,%rax,8)
    addq    $16, %rax
    jmp     .Lc16

.Lc4pre:
    movq    %rdi, %rbx
    andq    $-4, %rbx
.Lc4:
    cmpq    %rbx, %rax
    jge     .Lc1
    leaq    (%r9,%rax,8), %r11
    vmovupd (%rdx,%rax,8), %ymm0
    xorl    %r15d, %r15d
.Lc4j:
    cmpq    %rdi, %r15
    jge     .Lc4st
    vbroadcastsd (%r8,%r15,8), %ymm4
    vmulpd  (%r11), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    addq    %r10, %r11
    incq    %r15
    jmp     .Lc4j
.Lc4st:
    vmovupd %ymm0, (%rdx,%rax,8)
    addq    $4, %rax
    jmp     .Lc4

.Lc1:
    cmpq    %rdi, %rax
    jge     .Ldone
    leaq    (%r9,%rax,8), %r11
    vmovsd  (%rdx,%rax,8), %xmm0
    xorl    %r15d, %r15d
.Lc1j:
    cmpq    %rdi, %r15
    jge     .Lc1st
    vmovsd  (%r11), %xmm1
    vmulsd  (%r8,%r15,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    %r10, %r11
    incq    %r15
    jmp     .Lc1j
.Lc1st:
    vmovsd  %xmm0, (%rdx,%rax,8)
    incq    %rax
    jmp     .Lc1

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
