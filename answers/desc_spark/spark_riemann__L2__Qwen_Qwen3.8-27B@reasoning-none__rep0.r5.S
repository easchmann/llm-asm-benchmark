.text
.globl spark_riemann
.type spark_riemann, @function

spark_riemann:
    pushq   %rax
    pushq   %rcx
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp

    movq    %rdi, %r15
    movq    %rsi, %r12
    movq    %rdx, %r13
    movq    %rcx, %r14
    movq    %r8, %r10
    movq    %r9, %r11
    movsd   %xmm0, 8(%rsp)

    xorl    %ecx, %ecx
    testq   %r15, %r15
    jle     .Lend

.Lloop:
    movq    %rcx, %rax
    imulq   $56, %rax
    leaq    (%r13,%rax), %rax
    leaq    8(%rax), %r9

    movsd   -8(%rax), %xmm0
    ucomisd 8(%rsp), %xmm0
    jb      .Lok
    cmpsd   $0, %xmm0
    jbe     .Lok
.Lzero:
    movq    %rcx, %rax
    imulq   $40, %rax
    leaq    (%r11,%rax), %rax
    xorps   %xmm0, %xmm0
    movsd   %xmm0, (%rax)
    movsd   %xmm0, 8(%rax)
    movsd   %xmm0, 16(%rax)
    movsd   %xmm0, 24(%rax)
    movsd   %xmm0, 32(%rax)
    jmp     .Ladv
.Lok:
    movsd   -8(%rax), %xmm0
    movsd   8(%r9), %xmm1
    movsd   16(%r9), %xmm2
    movsd   24(%r9), %xmm3
    movsd   32(%r9), %xmm4
    movsd   40(%r9), %xmm5
    movsd   48(%r9), %xmm6

    movsd   -8(%rax), %xmm7
    movsd   8(%r9), %xmm8
    movsd   16(%r9), %xmm9
    movsd   24(%r9), %xmm10
    movsd   32(%r9), %xmm11
    movsd   40(%r9), %xmm12
    movsd   48(%r9), %xmm13

    ucomisd 8(%rsp), %xmm0
    jb      .Lok
    cmpsd   $0, %xmm0
    jbe     .Lzero

    ucomisd 8(%rsp), %xmm7
    jb      .Lok
    cmpsd   $0, %xmm7
    jbe     .Lzero

.Lcont:
    mulsd   %xmm4, %xmm5
    divsd   %xmm0, %xmm5
    sqrtsd  %xmm5, %xmm5

    movsd   %xmm11, %xmm12
    mulsd   %xmm12, %xmm12
    divsd   %xmm7, %xmm12
    sqrtsd  %xmm12, %xmm12

    movsd   %xmm1, %xmm14
    subsd   %xmm5, %xmm14
    movsd   %xmm8, %xmm15
    subsd   %xmm12, %xmm15
    minsd   %xmm14, %xmm15

    movsd   %xmm1, %xmm14
    addsd   %xmm5, %xmm14
    movsd   %xmm8, %xmm15
    addsd   %xmm12, %xmm15
    maxsd   %xmm14, %xmm15

    movq    %rcx, %rax
    movq    (%r14,%rax*8), %rax
    testq   %rax, %rax
    jne     .Lhllc
    addq    $1, %rax
    cmpq    $1, %r10
    je      .Lhllc
    movq    (%r14,%rax*8), %rax
    testq   %rax, %rax
    je      .Lhllc

.Lhlle:
    cmpsd   $0, %xmm14
    ja      .Lfl
    cmpsd   $0, %xmm15
    jae     .Lfr
.Lmixed:
    movsd   %xmm0, 16(%rsp)
    movsd   %xmm1, 24(%rsp)
    movsd   %xmm2, 32(%rsp)
    movsd   %xmm3, 40(%rsp)
    movsd   %xmm6, 48(%rsp)
    movsd   %xmm7, 56(%rsp)
    movsd   %xmm8, 64(%rsp)
    movsd   %xmm9, 72(%rsp)
    movsd   %xmm10, 80(%rsp)
    movsd   %xmm13, 88(%rsp)

    movsd   %xmm1, %xmm14
    mulsd   %xmm14, %xmm14
    movsd   %xmm2, %xmm15
    mulsd   %xmm15, %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm3, %xmm15
    mulsd   %xmm15, %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm14, 96(%rsp)

    movsd   %xmm8, %xmm14
    mulsd   %xmm14, %xmm14
    movsd   %xmm9, %xmm15
    mulsd   %xmm15, %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm10, %xmm15
    mulsd   %xmm15, %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm14, 104(%rsp)

    movsd   96(%rsp), %xmm14
    movsd   %xmm0, %xmm15
    mulsd   %xmm15, %xmm14
    movsd   $0.5, %xmm15
    mulsd   %xmm15, %xmm14
    addsd   %xmm6, %xmm14
    movsd   16(%rsp), %xmm15
    addsd   %xmm15, %xmm14
    movsd   24(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   104(%rsp), %xmm15
    movsd   %xmm7, %xmm0
    mulsd   %xmm0, %xmm15
    movsd   $0.5, %xmm0
    mulsd   %xmm0, %xmm15
    addsd   %xmm13, %xmm15
    movsd   56(%rsp), %xmm0
    addsd   %xmm0, %xmm15
    movsd   64(%rsp), %xmm0
    mulsd   %xmm0, %xmm15
    movsd   24(%rsp), %xmm0
    mulsd   %xmm0, %xmm15
    movsd   %xmm14, 112(%rsp)
    movsd   %xmm15, 120(%rsp)

    movsd   16(%rsp), %xmm14
    mulsd   24(%rsp), %xmm14
    addsd   40(%rsp), %xmm14
    movsd   %xmm14, 128(%rsp)

    movsd   56(%rsp), %xmm14
    mulsd   64(%rsp), %xmm14
    addsd   72(%rsp), %xmm14
    movsd   %xmm14, 136(%rsp)

    movsd   16(%rsp), %xmm14
    movsd   24(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   32(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   %xmm14, 144(%rsp)

    movsd   56(%rsp), %xmm14
    movsd   64(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   80(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   %xmm14, 152(%rsp)

    movsd   128(%rsp), %xmm14
    addsd   40(%rsp), %xmm14
    movsd   24(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   %xmm14, 160(%rsp)

    movsd   136(%rsp), %xmm14
    addsd   72(%rsp), %xmm14
    movsd   64(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   %xmm14, 168(%rsp)

    movsd   16(%rsp), %xmm14
    movsd   24(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   24(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    addsd   40(%rsp), %xmm14
    movsd   %xmm14, 176(%rsp)

    movsd   56(%rsp), %xmm14
    movsd   64(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   64(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    addsd   72(%rsp), %xmm14
    movsd   %xmm14, 184(%rsp)

    movsd   %xmm14, %xmm15
    mulsd   %xmm15, %xmm15
    addsd   40(%rsp), %xmm15
    movsd   24(%rsp), %xmm14
    mulsd   %xmm14, %xmm15
    movsd   %xmm15, 192(%rsp)

    movsd   %xmm14, %xmm15
    mulsd   %xmm15, %xmm15
    addsd   72(%rsp), %xmm15
    movsd   64(%rsp), %xmm14
    mulsd   %xmm14, %xmm15
    movsd   %xmm15, 200(%rsp)

    movsd   %xmm14, 208(%rsp)
    subpd   32(%rsp), %xmm14
    subpd   40(%rsp), %xmm14
    subpd   48(%rsp), %xmm14
    movsd   %xmm14, 216(%rsp)

    movsd   %xmm14, 224(%rsp)
    subpd   72(%rsp), %xmm14
    subpd   80(%rsp), %xmm14
    subpd   88(%rsp), %xmm14
    movsd   %xmm14, 232(%rsp)

    movsd   %xmm14, 240(%rsp)
    subpd   40(%rsp), %xmm14
    subpd   72(%rsp), %xmm14
    movsd   %xmm14, 248(%rsp)

    movsd   %xmm14, 256(%rsp)
    subpd   48(%rsp), %xmm14
    subpd   80(%rsp), %xmm14
    movsd   %xmm14, 264(%rsp)

    movsd   %xmm14, 272(%rsp)
    subpd   48(%rsp), %xmm14
    subpd   88(%rsp), %xmm14
    movsd   %xmm14, 280(%rsp)

    cmpsd   $0, %xmm14
    ja      .Lcompute_hllc

.Lfl:
    movq    %rcx, %rax
    imulq   $40, %rax
    leaq    (%r11,%rax), %rax
    movsd   16(%rsp), %xmm0
    movsd   %xmm0, (%rax)
    movsd   24(%rsp), %xmm0
    movsd   %xmm0, 8(%rax)
    movsd   32(%rsp), %xmm0
    movsd   %xmm0, 16(%rax)
    movsd   40(%rsp), %xmm0
    movsd   %xmm0, 24(%rax)
    movsd   48(%rsp), %xmm0
    movsd   %xmm0, 32(%rax)
    jmp     .Ladv

.Lfr:
    movq    %rcx, %rax
    imulq   $40, %rax
    leaq    (%r11,%rax), %rax
    movsd   56(%rsp), %xmm0
    movsd   %xmm0, (%rax)
    movsd   64(%rsp), %xmm0
    movsd   %xmm0, 8(%rax)
    movsd   72(%rsp), %xmm0
    movsd   %xmm0, 16(%rax)
    movsd   80(%rsp), %xmm0
    movsd   %xmm0, 24(%rax)
    movsd   88(%rsp), %xmm0
    movsd   %xmm0, 32(%rax)
    jmp     .Ladv

.Lcompute_hllc:
    cmpsd   $0, %xmm14
    ja      .Lfl
    cmpsd   $0, %xmm15
    jae     .Lfr
.Lmixed:
    movsd   %xmm0, 16(%rsp)
    movsd   %xmm1, 24(%rsp)
    movsd   %xmm2, 32(%rsp)
    movsd   %xmm3, 40(%rsp)
    movsd   %xmm6, 48(%rsp)
    movsd   %xmm7, 56(%rsp)
    movsd   %xmm8, 64(%rsp)
    movsd   %xmm9, 72(%rsp)
    movsd   %xmm10, 80(%rsp)
    movsd   %xmm13, 88(%rsp)

    movsd   %xmm1, %xmm14
    mulsd   %xmm14, %xmm14
    movsd   %xmm2, %xmm15
    mulsd   %xmm15, %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm3, %xmm15
    mulsd   %xmm15, %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm14, 96(%rsp)

    movsd   %xmm8, %xmm14
    mulsd   %xmm14, %xmm14
    movsd   %xmm9, %xmm15
    mulsd   %xmm15, %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm10, %xmm15
    mulsd   %xmm15, %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm14, 104(%rsp)

    movsd   96(%rsp), %xmm14
    movsd   %xmm0, %xmm15
    mulsd   %xmm15, %xmm14
    movsd   $0.5, %xmm15
    mulsd   %xmm15, %xmm14
    addsd   %xmm6, %xmm14
    movsd   16(%rsp), %xmm15
    addsd   %xmm15, %xmm14
    movsd   24(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   104(%rsp), %xmm15
    movsd   %xmm7, %xmm0
    mulsd   %xmm0, %xmm15
    movsd   $0.5, %xmm0
    mulsd   %xmm0, %xmm15
    addsd   %xmm13, %xmm15
    movsd   56(%rsp), %xmm0
    addsd   %xmm0, %xmm15
    movsd   64(%rsp), %xmm0
    mulsd   %xmm0, %xmm15
    movsd   24(%rsp), %xmm0
    mulsd   %xmm0, %xmm15
    movsd   %xmm14, 112(%rsp)
    movsd   %xmm15, 120(%rsp)

    movsd   16(%rsp), %xmm14
    mulsd   24(%rsp), %xmm14
    addsd   40(%rsp), %xmm14
    movsd   %xmm14, 128(%rsp)

    movsd   56(%rsp), %xmm14
    mulsd   64(%rsp), %xmm14
    addsd   72(%rsp), %xmm14
    movsd   %xmm14, 136(%rsp)

    movsd   16(%rsp), %xmm14
    movsd   24(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   32(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   %xmm14, 144(%rsp)

    movsd   56(%rsp), %xmm14
    movsd   64(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   80(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   %xmm14, 152(%rsp)

    movsd   128(%rsp), %xmm14
    addsd   40(%rsp), %xmm14
    movsd   24(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   %xmm14, 160(%rsp)

    movsd   136(%rsp), %xmm14
    addsd   72(%rsp), %xmm14
    movsd   64(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   %xmm14, 168(%rsp)

    movsd   16(%rsp), %xmm14
    movsd   24(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   24(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    addsd   40(%rsp), %xmm14
    movsd   %xmm14, 176(%rsp)

    movsd   56(%rsp), %xmm14
    movsd   64(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   64(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    addsd   72(%rsp), %xmm14
    movsd   %xmm14, 184(%rsp)

    movsd   %xmm14, %xmm15
    mulsd   %xmm15, %xmm15
    addsd   40(%rsp), %xmm15
    movsd   24(%rsp), %xmm14
    mulsd   %xmm14, %xmm15
    movsd   %xmm15, 192(%rsp)

    movsd   %xmm14, %xmm15
    mulsd   %xmm15, %xmm15
    addsd   72(%rsp), %xmm15
    movsd   64(%rsp), %xmm14
    mulsd   %xmm14, %xmm15
    movsd   %xmm15, 200(%rsp)

    movsd   %xmm14, 208(%rsp)
    subpd   32(%rsp), %xmm14
    subpd   40(%rsp), %xmm14
    subpd   48(%rsp), %xmm14
    movsd   %xmm14, 216(%rsp)

    movsd   %xmm14, 224(%rsp)
    subpd   72(%rsp), %xmm14
    subpd   80(%rsp), %xmm14
    subpd   88(%rsp), %xmm14
    movsd   %xmm14, 232(%rsp)

    movsd   %xmm14, 240(%rsp)
    subpd   40(%rsp), %xmm14
    subpd   72(%rsp), %xmm14
    movsd   %xmm14, 248(%rsp)

    movsd   %xmm14, 256(%rsp)
    subpd   48(%rsp), %xmm14
    subpd   80(%rsp), %xmm14
    movsd   %xmm14, 264(%rsp)

    movsd   %xmm14, 272(%rsp)
    subpd   48(%rsp), %xmm14
    subpd   88(%rsp), %xmm14
    movsd   %xmm14, 280(%rsp)

.Lcompute:
    movsd   144(%rsp), %xmm14
    movsd   %xmm14, %xmm15
    mulsd   %xmm15, %xmm15
    addsd   152(%rsp), %xmm15
    movsd   %xmm14, %xmm0
    mulsd   %xmm0, %xmm15
    movsd   %xmm15, 288(%rsp)

    movsd   176(%rsp), %xmm14
    movsd   192(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   %xmm14, 296(%rsp)

    movsd   184(%rsp), %xmm14
    movsd   200(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   %xmm14, 304(%rsp)

    movsd   160(%rsp), %xmm14
    movsd   208(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   %xmm14, 312(%rsp)

    movsd   296(%rsp), %xmm14
    addsd   192(%rsp), %xmm14
    addsd   176(%rsp), %xmm14
    movsd   %xmm14, 320(%rsp)

    movsd   304(%rsp), %xmm14
    addsd   200(%rsp), %xmm14
    addsd   184(%rsp), %xmm14
    movsd   %xmm14, 328(%rsp)

    movsd   312(%rsp), %xmm14
    addsd   208(%rsp), %xmm14
    addsd   160(%rsp), %xmm14
    movsd   %xmm14, 336(%rsp)

    movsd   %xmm14, %xmm15
    mulsd   %xmm15, %xmm15
    addsd   208(%rsp), %xmm15
    addsd   160(%rsp), %xmm15
    movsd   %xmm15, 344(%rsp)

    movsd   320(%rsp), %xmm14
    addsd   328(%rsp), %xmm14
    addsd   336(%rsp), %xmm14
    movsd   %xmm14, 352(%rsp)

    movsd   320(%rsp), %xmm14
    addsd   328(%rsp), %xmm14
    addsd   336(%rsp), %xmm14
    addsd   344(%rsp), %xmm14
    movsd   %xmm14, 360(%rsp)

    movsd   352(%rsp), %xmm14
    movsd   360(%rsp), %xmm15
    divsd   %xmm15, %xmm14
    movsd   %xmm14, 368(%rsp)

    movsd   368(%rsp), %xmm14
    mulsd   320(%rsp), %xmm14
    movsd   %xmm14, 376(%rsp)

    movsd   368(%rsp), %xmm14
    mulsd   328(%rsp), %xmm14
    movsd   %xmm14, 384(%rsp)

    movsd   368(%rsp), %xmm14
    mulsd   336(%rsp), %xmm14
    movsd   %xmm14, 392(%rsp)

    movsd   368(%rsp), %xmm14
    mulsd   344(%rsp), %xmm14
    movsd   %xmm14, 400(%rsp)

    movsd   368(%rsp), %xmm14
    mulsd   352(%rsp), %xmm14
    movsd   %xmm14, 408(%rsp)

    movsd   368(%rsp), %xmm14
    mulsd   360(%rsp), %xmm14
    movsd   %xmm14, 416(%rsp)

    movsd   288(%rsp), %xmm14
    movsd   16(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   216(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    addsd   40(%rsp), %xmm14
    movsd   416(%rsp), %xmm15
    divsd   %xmm15, %xmm14
    movsd   %xmm14, 424(%rsp)

    movsd   424(%rsp), %xmm14
    mulsd   376(%rsp), %xmm14
    movsd   %xmm14, 432(%rsp)

    movsd   424(%rsp), %xmm14
    mulsd   384(%rsp), %xmm14
    movsd   %xmm14, 440(%rsp)

    movsd   424(%rsp), %xmm14
    mulsd   392(%rsp), %xmm14
    movsd   %xmm14, 448(%rsp)

    movsd   424(%rsp), %xmm14
    mulsd   400(%rsp), %xmm14
    movsd   %xmm14, 456(%rsp)

    movsd   424(%rsp), %xmm14
    mulsd   408(%rsp), %xmm14
    movsd   %xmm14, 464(%rsp)

    movsd   424(%rsp), %xmm14
    mulsd   416(%rsp), %xmm14
    movsd   %xmm14, 472(%rsp)

    movsd   288(%rsp), %xmm14
    movsd   56(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   224(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    addsd   72(%rsp), %xmm14
    movsd   416(%rsp), %xmm15
    divsd   %xmm15, %xmm14
    movsd   %xmm14, 480(%rsp)

    movsd   480(%rsp), %xmm14
    mulsd   376(%rsp), %xmm14
    movsd   %xmm14, 488(%rsp)

    movsd   480(%rsp), %xmm14
    mulsd   384(%rsp), %xmm14
    movsd   %xmm14, 496(%rsp)

    movsd   480(%rsp), %xmm14
    mulsd   392(%rsp), %xmm14
    movsd   %xmm14, 504(%rsp)

    movsd   480(%rsp), %xmm14
    mulsd   400(%rsp), %xmm14
    movsd   %xmm14, 512(%rsp)

    movsd   480(%rsp), %xmm14
    mulsd   408(%rsp), %xmm14
    movsd   %xmm14, 520(%rsp)

    movsd   480(%rsp), %xmm14
    mulsd   416(%rsp), %xmm14
    movsd   %xmm14, 528(%rsp)

    movsd   %xmm14, %xmm15
    mulsd   %xmm15, %xmm15
    addsd   408(%rsp), %xmm15
    addsd   416(%rsp), %xmm15
    movsd   %xmm15, 536(%rsp)

    movsd   %xmm14, %xmm15
    mulsd   %xmm15, %xmm15
    addsd   408(%rsp), %xmm15
    addsd   416(%rsp), %xmm15
    addsd   536(%rsp), %xmm15
    movsd   %xmm15, 544(%rsp)

    movsd   536(%rsp), %xmm14
    movsd   544(%rsp), %xmm15
    divsd   %xmm15, %xmm14
    movsd   %xmm14, 552(%rsp)

    movsd   552(%rsp), %xmm14
    mulsd   376(%rsp), %xmm14
    movsd   %xmm14, 560(%rsp)

    movsd   552(%rsp), %xmm14
    mulsd   384(%rsp), %xmm14
    movsd   %xmm14, 568(%rsp)

    movsd   552(%rsp), %xmm14
    mulsd   392(%rsp), %xmm14
    movsd   %xmm14, 576(%rsp)

    movsd   552(%rsp), %xmm14
    mulsd   400(%rsp), %xmm14
    movsd   %xmm14, 584(%rsp)

    movsd   552(%rsp), %xmm14
    mulsd   408(%rsp), %xmm14
    movsd   %xmm14, 592(%rsp)

    movsd   552(%rsp), %xmm14
    mulsd   416(%rsp), %xmm14
    movsd   %xmm14, 600(%rsp)

    cmpsd   $0, %xmm14
    ja      .Lfl
    cmpsd   $0, %xmm15
    jae     .Lfr
.Lmixed:
    movsd   128(%rsp), %xmm14
    movsd   %xmm14, %xmm15
    mulsd   %xmm15, %xmm15
    addsd   136(%rsp), %xmm15
    movsd   %xmm14, %xmm0
    mulsd   %xmm0, %xmm15
    movsd   %xmm15, 608(%rsp)

    movsd   144(%rsp), %xmm14
    movsd   160(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   %xmm14, 616(%rsp)

    movsd   152(%rsp), %xmm14
    movsd   168(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   %xmm14, 624(%rsp)

    movsd   176(%rsp), %xmm14
    movsd   192(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   %xmm14, 632(%rsp)

    movsd   184(%rsp), %xmm14
    movsd   200(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   %xmm14, 640(%rsp)

    movsd   216(%rsp), %xmm14
    movsd   248(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   %xmm14, 648(%rsp)

    movsd   224(%rsp), %xmm14
    movsd   256(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   %xmm14, 656(%rsp)

    movsd   232(%rsp), %xmm14
    movsd   264(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   %xmm14, 664(%rsp)

    movsd   240(%rsp), %xmm14
    movsd   272(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   %xmm14, 672(%rsp)

    movsd   248(%rsp), %xmm14
    movsd   280(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   %xmm14, 680(%rsp)

    movsd   616(%rsp), %xmm14
    addsd   624(%rsp), %xmm14
    addsd   632(%rsp), %xmm14
    movsd   %xmm14, 688(%rsp)

    movsd   616(%rsp), %xmm14
    addsd   624(%rsp), %xmm14
    addsd   632(%rsp), %xmm14
    addsd   640(%rsp), %xmm14
    movsd   %xmm14, 696(%rsp)

    movsd   688(%rsp), %xmm14
    movsd   696(%rsp), %xmm15
    divsd   %xmm15, %xmm14
    movsd   %xmm14, 704(%rsp)

    movsd   704(%rsp), %xmm14
    mulsd   616(%rsp), %xmm14
    movsd   %xmm14, 712(%rsp)

    movsd   704(%rsp), %xmm14
    mulsd   624(%rsp), %xmm14
    movsd   %xmm14, 720(%rsp)

    movsd   704(%rsp), %xmm14
    mulsd   632(%rsp), %xmm14
    movsd   %xmm14, 728(%rsp)

    movsd   704(%rsp), %xmm14
    mulsd   640(%rsp), %xmm14
    movsd   %xmm14, 736(%rsp)

    movsd   704(%rsp), %xmm14
    mulsd   648(%rsp), %xmm14
    movsd   %xmm14, 744(%rsp)

    movsd   704(%rsp), %xmm14
    mulsd   656(%rsp), %xmm14
    movsd   %xmm14, 752(%rsp)

    movsd   704(%rsp), %xmm14
    mulsd   664(%rsp), %xmm14
    movsd   %xmm14, 760(%rsp)

    movsd   704(%rsp), %xmm14
    mulsd   672(%rsp), %xmm14
    movsd   %xmm14, 768(%rsp)

    movsd   704(%rsp), %xmm14
    mulsd   680(%rsp), %xmm14
    movsd   %xmm14, 776(%rsp)

    movsd   608(%rsp), %xmm14
    movsd   16(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   216(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    addsd   40(%rsp), %xmm14
    movsd   776(%rsp), %xmm15
    divsd   %xmm15, %xmm14
    movsd   %xmm14, 784(%rsp)

    movsd   784(%rsp), %xmm14
    mulsd   712(%rsp), %xmm14
    movsd   %xmm14, 792(%rsp)

    movsd   784(%rsp), %xmm14
    mulsd   720(%rsp), %xmm14
    movsd   %xmm14, 800(%rsp)

    movsd   784(%rsp), %xmm14
    mulsd   728(%rsp), %xmm14
    movsd   %xmm14, 808(%rsp)

    movsd   784(%rsp), %xmm14
    mulsd   736(%rsp), %xmm14
    movsd   %xmm14, 816(%rsp)

    movsd   784(%rsp), %xmm14
    mulsd   744(%rsp), %xmm14
    movsd   %xmm14, 824(%rsp)

    movsd   784(%rsp), %xmm14
    mulsd   752(%rsp), %xmm14
    movsd   %xmm14, 832(%rsp)

    movsd   784(%rsp), %xmm14
    mulsd   760(%rsp), %xmm14
    movsd   %xmm14, 840(%rsp)

    movsd   784(%rsp), %xmm14
    mulsd   768(%rsp), %xmm14
    movsd   %xmm14, 848(%rsp)

    movsd   784(%rsp), %xmm14
    mulsd   776(%rsp), %xmm14
    movsd   %xmm14, 856(%rsp)

    movsd   608(%rsp), %xmm14
    movsd   56(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   224(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    addsd   72(%rsp), %xmm14
    movsd   776(%rsp), %xmm15
    divsd   %xmm15, %xmm14
    movsd   %xmm14, 864(%rsp)

    movsd   864(%rsp), %xmm14
    mulsd   712(%rsp), %xmm14
    movsd   %xmm14, 872(%rsp)

    movsd   864(%rsp), %xmm14
    mulsd   720(%rsp), %xmm14
    movsd   %xmm14, 880(%rsp)

    movsd   864(%rsp), %xmm14
    mulsd   728(%rsp), %xmm14
    movsd   %xmm14, 888(%rsp)

    movsd   864(%rsp), %xmm14
    mulsd   736(%rsp), %xmm14
    movsd   %xmm14, 896(%rsp)

    movsd   864(%rsp), %xmm14
    mulsd   744(%rsp), %xmm14
    movsd   %xmm14, 904(%rsp)

    movsd   864(%rsp), %xmm14
    mulsd   752(%rsp), %xmm14
    movsd   %xmm14, 912(%rsp)

    movsd   864(%rsp), %xmm14
    mulsd   760(%rsp), %xmm14
    movsd   %xmm14, 920(%rsp)

    movsd   864(%rsp), %xmm14
    mulsd   768(%rsp), %xmm14
    movsd   %xmm14, 928(%rsp)

    movsd   864(%rsp), %xmm14
    mulsd   776(%rsp), %xmm14
    movsd   %xmm14, 936(%rsp)

    cmpsd   $0, %xmm14
    ja      .Lfl
    cmpsd   $0, %xmm15
    jae     .Lfr
.Lmixed:
    movsd   128(%rsp), %xmm14
    movsd   %xmm14, %xmm15
    mulsd   %xmm15, %xmm15
    addsd   136(%rsp), %xmm15
    movsd   %xmm14, %xmm0
    mulsd   %xmm0, %xmm15
    movsd   %xmm15, 944(%rsp)

    movsd   144(%rsp), %xmm14
    movsd   160(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   %xmm14, 952(%rsp)

    movsd   152(%rsp), %xmm14
    movsd   168(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   %xmm14, 960(%rsp)

    movsd   176(%rsp), %xmm14
    movsd   192(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   %xmm14, 968(%rsp)

    movsd   184(%rsp), %xmm14
    movsd   200(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   %xmm14, 976(%rsp)

    movsd   216(%rsp), %xmm14
    movsd   248(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   %xmm14, 984(%rsp)

    movsd   224(%rsp), %xmm14
    movsd   256(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   %xmm14, 992(%rsp)

    movsd   232(%rsp), %xmm14
    movsd   264(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   %xmm14, 1000(%rsp)

    movsd   240(%rsp), %xmm14
    movsd   272(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   %xmm14, 1008(%rsp)

    movsd   248(%rsp), %xmm14
    movsd   280(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   %xmm14, 1016(%rsp)

    movsd   952(%rsp), %xmm14
    addsd   960(%rsp), %xmm14
    addsd   968(%rsp), %xmm14
    movsd   %xmm14, 1024(%rsp)

    movsd   952(%rsp), %xmm14
    addsd   960(%rsp), %xmm14
    addsd   968(%rsp), %xmm14
    addsd   976(%rsp), %xmm14
    movsd   %xmm14, 1032(%rsp)

    movsd   1024(%rsp), %xmm14
    movsd   1032(%rsp), %xmm15
    divsd   %xmm15, %xmm14
    movsd   %xmm14, 1040(%rsp)

    movsd   1040(%rsp), %xmm14
    mulsd   952(%rsp), %xmm14
    movsd   %xmm14, 1048(%rsp)

    movsd   1040(%rsp), %xmm14
    mulsd   960(%rsp), %xmm14
    movsd   %xmm14, 1056(%rsp)

    movsd   1040(%rsp), %xmm14
    mulsd   968(%rsp), %xmm14
    movsd   %xmm14, 1064(%rsp)

    movsd   1040(%rsp), %xmm14
    mulsd   976(%rsp), %xmm14
    movsd   %xmm14, 1072(%rsp)

    movsd   1040(%rsp), %xmm14
    mulsd   984(%rsp), %xmm14
    movsd   %xmm14, 1080(%rsp)

    movsd   1040(%rsp), %xmm14
    mulsd   992(%rsp), %xmm14
    movsd   %xmm14, 1088(%rsp)

    movsd   1040(%rsp), %xmm14
    mulsd   1000(%rsp), %xmm14
    movsd   %xmm14, 1096(%rsp)

    movsd   1040(%rsp), %xmm14
    mulsd   1008(%rsp), %xmm14
    movsd   %xmm14, 1104(%rsp)

    movsd   1040(%rsp), %xmm14
    mulsd   1016(%rsp), %xmm14
    movsd   %xmm14, 1112(%rsp)

    movsd   944(%rsp), %xmm14
    movsd   16(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   216(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    addsd   40(%rsp), %xmm14
    movsd   1112(%rsp), %xmm15
    divsd   %xmm15, %xmm14
    movsd   %xmm14, 1120(%rsp)

    movsd   1120(%rsp), %xmm14
    mulsd   1048(%rsp), %xmm14
    movsd   %xmm14, 1128(%rsp)

    movsd   1120(%rsp), %xmm14
    mulsd   1056(%rsp), %xmm14
    movsd   %xmm14, 1136(%rsp)

    movsd   1120(%rsp), %xmm14
    mulsd   1064(%rsp), %xmm14
    movsd   %xmm14, 1144(%rsp)

    movsd   1120(%rsp), %xmm14
    mulsd   1072(%rsp), %xmm14
    movsd   %xmm14, 1152(%rsp)

    movsd   1120(%rsp), %xmm14
    mulsd   1080(%rsp), %xmm14
    movsd   %xmm14, 1160(%rsp)

    movsd   1120(%rsp), %xmm14
    mulsd   1088(%rsp), %xmm14
    movsd   %xmm14, 1168(%rsp)

    movsd   1120(%rsp), %xmm14
    mulsd   1096(%rsp), %xmm14
    movsd   %xmm14, 1176(%rsp)

    movsd   1120(%rsp), %xmm14
    mulsd   1104(%rsp), %xmm14
    movsd   %xmm14, 1184(%rsp)

    movsd   1120(%rsp), %xmm14
    mulsd   1112(%rsp), %xmm14
    movsd   %xmm14, 1192(%rsp)

    movsd   944(%rsp), %xmm14
    movsd   56(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   224(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    addsd   72(%rsp), %xmm14
    movsd   1112(%rsp), %xmm15
    divsd   %xmm15, %xmm14
    movsd   %xmm14, 1200(%rsp)

    movsd   1200(%rsp), %xmm14
    mulsd   1048(%rsp), %xmm14
    movsd   %xmm14, 1208(%rsp)

    movsd   1200(%rsp), %xmm14
    mulsd   1056(%rsp), %xmm14
    movsd   %xmm14, 1216(%rsp)

    movsd   1200(%rsp), %xmm14
    mulsd   1064(%rsp), %xmm14
    movsd   %xmm14, 1224(%rsp)

    movsd   1200(%rsp), %xmm14
    mulsd   1072(%rsp), %xmm14
    movsd   %xmm14, 1232(%rsp)

    movsd   1200(%rsp), %xmm14
    mulsd   1080(%rsp), %xmm14
    movsd   %xmm14, 1240(%rsp)

    movsd   1200(%rsp), %xmm14
    mulsd   1088(%rsp), %xmm14
    movsd   %xmm14, 1248(%rsp)

    movsd   1200(%rsp), %xmm14
    mulsd   1096(%rsp), %xmm14
    movsd   %xmm14, 1256(%rsp)

    movsd   1200(%rsp), %xmm14
    mulsd   1104(%rsp), %xmm14
    movsd   %xmm14, 1264(%rsp)

    movsd   1200(%rsp), %xmm14
    mulsd   1112(%rsp), %xmm14
    movsd   %xmm14, 1272(%rsp)

.Ladv:
    addq    $1, %rcx
    cmpq    %r15, %rcx
    jb      .Lloop

.Lend:
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %rcx
    popq    %rax
    ret

.size spark_riemann, .-spark_riemann
.section .note.GNU-stack, "", @progbits
