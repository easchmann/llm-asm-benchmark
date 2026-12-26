    .text
    .globl cg
    .type cg, @function

cg:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp
    subq    $128, %rsp

    movq    64(%rbp), %r10
    movq    %rdi, %r13
    movq    %rsi, %r14
    movq    %rdx, %r15
    movq    %rcx, -48(%rbp)
    movq    %r8,  %rbx

    movq    %r13, %rax
    imulq   %r14, %rax
    imulq   %r15, %rax
    movq    %rax, %r8

    movq    %r14, %rax
    imulq   %r15, %rax
    movq    %rax, -8(%rbp)

    leaq    (%r10, %r8, 8), %r11
    leaq    (%r10, %r8, 16), %r12

    # r = b - A*x
    xorq    %rcx, %rcx
.Ll1:
    cmpq    %r8, %rcx
    jge     .Ll1d
    movq    %rcx, %rax
    xorq    %r14, %r14
    divq    %r15
    movq    %r14, %rsi
    movq    %rax, %rax
    xorq    %r14, %r14
    divq    %r14
    movq    %rdx, %rdi
    movq    %rax, -56(%rbp)
    movq    %rdi, -64(%rbp)
    movq    %rsi, -72(%rbp)

    leaq    (%r9, %rcx, 8), %rax
    movsd   (%rax), %xmm0
    movsd   (%rax), %xmm1
    addsd   %xmm1, %xmm0
    addsd   %xmm1, %xmm0
    addsd   %xmm1, %xmm0
    addsd   %xmm1, %xmm0
    addsd   %xmm1, %xmm0

    movq    -72(%rbp), %rax
    testq   %rax, %rax
    jz      .Lskm
    leaq    (%r9, %rcx, 8), %rax
    movsd   -8(%rax), %xmm1
    subsd   %xmm1, %xmm0
.Lskm:
    movq    -72(%rbp), %rax
    leaq    1(%rax), %rax
    cmpq    %r15, %rax
    jge     .Lskp
    leaq    (%r9, %rcx, 8), %rax
    movsd   8(%rax), %xmm1
    subsd   %xmm1, %xmm0
.Lskp:

    movq    -64(%rbp), %rax
    testq   %rax, %rax
    jz      .Lsjm
    movq    %rcx, %rax
    leaq    (%r9, %rax, 8), %rax
    movq    %r15, %rdx
    leaq    (%rax, %rdx, -8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.Lsjm:
    movq    -64(%rbp), %rax
    leaq    1(%rax), %rax
    cmpq    %r14, %rax
    jge     .Lsjp
    movq    %rcx, %rax
    leaq    (%r9, %rax, 8), %rax
    movq    %r15, %rdx
    leaq    (%rax, %rdx, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.Lsjp:

    movq    -56(%rbp), %rax
    testq   %rax, %rax
    jz      .Lsim
    movq    %rcx, %rax
    leaq    (%r9, %rax, 8), %rax
    movq    -8(%rbp), %rdx
    leaq    (%rax, %rdx, -8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.Lsim:
    movq    -56(%rbp), %rax
    leaq    1(%rax), %rax
    cmpq    %r13, %rax
    jge     .Lsip
    movq    %rcx, %rax
    leaq    (%r9, %rax, 8), %rax
    movq    -8(%rbp), %rdx
    leaq    (%rax, %rdx, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.Lsip:

    leaq    (%r11, %rcx, 8), %rax
    movsd   %xmm0, (%rax)
    incq    %rcx
    jmp     .Ll1
.Ll1d:

    xorq    %rcx, %rcx
.Ll2:
    cmpq    %r8, %rcx
    jge     .Ll2d
    leaq    (%rbx, %rcx, 8), %rax
    leaq    (%r11, %rcx, 8), %rdx
    movsd   (%rax), %xmm0
    movsd   (%rdx), %xmm1
    subsd   %xmm1, %xmm0
    leaq    (%r10, %rcx, 8), %rax
    movsd   %xmm0, (%rax)
    incq    %rcx
    jmp     .Ll2
.Ll2d:

    xorq    %rcx, %rcx
    xorpd   %xmm0, %xmm0
.Ll3:
    cmpq    %r8, %rcx
    jge     .Ll3d
    leaq    (%r10, %rcx, 8), %rax
    movsd   (%rax), %xmm1
    mulpd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Ll3
.Ll3d:

    movq    -48(%rbp), %rax
    testq   %rax, %rax
    jz      .Lret

    xorq    %rcx, %rcx
.Ll4:
    cmpq    %r8, %rcx
    jge     .Ll4d
    leaq    (%r10, %rcx, 8), %rax
    leaq    (%r12, %rcx, 8), %rdx
    movsd   (%rax), %xmm0
    movsd   %xmm0, (%rdx)
    incq    %rcx
    jmp     .Ll4
.Ll4d:

    movq    -48(%rbp), %rcx
.Lcg:
    testq   %rcx, %rcx
    jz      .Lcgd

    xorq    %rdx, %rdx
.Lap:
    cmpq    %r8, %rdx
    jge     .Lapd
    movq    %rdx, %rax
    xorq    %r14, %r14
    divq    %r15
    movq    %r14, %rsi
    movq    %rax, %rax
    xorq    %r14, %r14
    divq    %r14
    movq    %rdx, -112(%rbp)
    movq    %rax, -56(%rbp)
    movq    %r14, -64(%rbp)
    movq    %rsi, -72(%rbp)

    leaq    (%r12, -112(%rbp), 8), %rax
    movsd   (%rax), %xmm0
    movsd   (%rax), %xmm1
    addsd   %xmm1, %xmm0
    addsd   %xmm1, %xmm0
    addsd   %xmm1, %xmm0
    addsd   %xmm1, %xmm0
    addsd   %xmm1, %xmm0

    movq    -72(%rbp), %rax
    testq   %rax, %rax
    jz      .La1
    leaq    (%r12, -112(%rbp), 8), %rax
    movsd   -8(%rax), %xmm1
    subsd   %xmm1, %xmm0
.La1:
    movq    -72(%rbp), %rax
    leaq    1(%rax), %rax
    cmpq    %r15, %rax
    jge     .La2
    leaq    (%r12, -112(%rbp), 8), %rax
    movsd   8(%rax), %xmm1
    subsd   %xmm1, %xmm0
.La2:
    movq    -64(%rbp), %rax
    testq   %rax, %rax
    jz      .La3
    movq    -112(%rbp), %rax
    leaq    (%r12, %rax, 8), %rax
    movq    %r15, %rdx
    leaq    (%rax, %rdx, -8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.La3:
    movq    -64(%rbp), %rax
    leaq    1(%rax), %rax
    cmpq    %r14, %rax
    jge     .La4
    movq    -112(%rbp), %rax
    leaq    (%r12, %rax, 8), %rax
    movq    %r15, %rdx
    leaq    (%rax, %rdx, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.La4:
    movq    -56(%rbp), %rax
    testq   %rax, %rax
    jz      .La5
    movq    -112(%rbp), %rax
    leaq    (%r12, %rax, 8), %rax
    movq    -8(%rbp), %rdx
    leaq    (%rax, %rdx, -8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.La5:
    movq    -56(%rbp), %rax
    leaq    1(%rax), %rax
    cmpq    %r13, %rax
    jge     .La6
    movq    -112(%rbp), %rax
    leaq    (%r12, %rax, 8), %rax
    movq    -8(%rbp), %rdx
    leaq    (%rax, %rdx, 8), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm1, %xmm0
.La6:
    leaq    (%r11, -112(%rbp), 8), %rax
    movsd   %xmm0, (%rax)
    incq    %rdx
    jmp     .Lap
.Lapd:

    # pAp = p^T * (A*p)
    xorq    %rdx, %rdx
    xorpd   %xmm1, %xmm1
.LpAp:
    cmpq    %r8, %rdx
    jge     .LpApd
    leaq    (%r12, %rdx, 8), %rax
    leaq    (%r11, %rdx, 8), %r15
    movsd   (%rax), %xmm2
    movsd   (%r15), %xmm3
    mulpd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1
    incq    %rdx
    jmp     .LpAp
.LpApd:

    # alpha = rr / pAp
    divsd   %xmm1, %xmm0

    # x += alpha * p
    xorq    %rdx, %rdx
.Lxupd:
    cmpq    %r8, %rdx
    jge     .Lxupdd
    leaq    (%r9, %rdx, 8), %rax
    leaq    (%r12, %rdx, 8), %r15
    movsd   (%rax), %xmm2
    movsd   (%r15), %xmm3
    mulsd   %xmm0, %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%rax)
    incq    %rdx
    jmp     .Lxupd
.Lxupdd:

    # r -= alpha * (A*p)
    xorq    %rdx, %rdx
.Lrupd:
    cmpq    %r8, %rdx
    jge     .Lrupdd
    leaq    (%r10, %rdx, 8), %rax
    leaq    (%r11, %rdx, 8), %r15
    movsd   (%rax), %xmm2
    movsd   (%r15), %xmm3
    mulsd   %xmm0, %xmm3
    subsd   %xmm3, %xmm2
    movsd   %xmm2, (%rax)
    incq    %rdx
    jmp     .Lrupd
.Lrupdd:

    # rr_new = r^T r
    xorq    %rdx, %rdx
    xorpd   %xmm2, %xmm2
.Lrrn:
    cmpq    %r8, %rdx
    jge     .Lrrnd
    leaq    (%r10, %rdx, 8), %rax
    movsd   (%rax), %xmm3
    mulpd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    incq    %rdx
    jmp     .Lrrn
.Lrrnd:

    # beta = rr_new / rr
    movsd   %xmm0, %xmm3
    divsd   %xmm3, %xmm2
    # xmm2 = beta, xmm0 = rr (old), xmm3 will hold new rr

    # p = r + beta * p
    xorq    %rdx, %rdx
.Lpupd:
    cmpq    %r8, %rdx
    jge     .Lpupdd
    leaq    (%r12, %rdx, 8), %rax
    leaq    (%r10, %rdx, 8), %r15
    movsd   (%r15), %xmm3
    movsd   (%rax), %xmm4
    mulsd   %xmm2, %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%rax)
    incq    %rdx
    jmp     .Lpupd
.Lpupdd:

    # rr = rr_new
    movsd   %xmm2, %xmm0
    decq    %rcx
    jmp     .Lcg
.Lcgd:

.Lret:
    movsd   %xmm0, %rax
    movq    %rbp, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size cg, .-cg
