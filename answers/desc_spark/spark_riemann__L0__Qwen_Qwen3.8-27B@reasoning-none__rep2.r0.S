.text
.globl spark_riemann
.type spark_riemann, @function

spark_riemann:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $208, %rsp

    movq    %rdi, 152(%rsp)
    movq    %rsi, 160(%rsp)
    movq    %rdx, 168(%rsp)
    movq    %rcx, 176(%rsp)
    movq    %r8,  184(%rsp)
    movsd   %xmm0, 192(%rsp)
    movq    %r9,  200(%rsp)

    xorl    %eax, %eax

.loop_top:
    movl    %eax, %r12d
    cmpq    %r12, 152(%rsp)
    jg      .loop_end

    leaq    168(%rsp), %rcx
    movq    %r12, %rdx
    imulq   $56, %rdx
    addq    %rcx, %rdx
    movq    %rdx, 8(%rsp)

    leaq    160(%rsp), %rcx
    movq    %r12, %rdx
    addq    $1, %rdx
    imulq   $56, %rdx
    addq    %rcx, %rdx
    movq    %rdx, 16(%rsp)

    leaq    200(%rsp), %rcx
    movq    %r12, %rdx
    imulq   $40, %rdx
    addq    %rcx, %rdx
    movq    %rdx, 24(%rsp)

    movq    8(%rsp), %rcx
    movsd   0(%rcx), %xmm1
    movsd   8(%rcx), %xmm2
    movsd   32(%rcx), %xmm3

    movq    16(%rsp), %rdx
    movsd   0(%rdx), %xmm4
    movsd   8(%rdx), %xmm5
    movsd   32(%rdx), %xmm6

    movsd   192(%rsp), %xmm0

    ucomisd %xmm1, %xmm0
    jp      .chk2
    jbe     .chk2
    xorpd   %xmm7, %xmm7
    ucomisd %xmm7, %xmm1
    jp      .chk2
    jbe     .chk2
    jmp     .zero

.chk2:
    ucomisd %xmm4, %xmm0
    jp      .chk3
    jbe     .chk3
    ucomisd %xmm7, %xmm4
    jp      .chk3
    jbe     .chk3
    jmp     .zero

.chk3:
    ucomisd %xmm3, %xmm0
    jp      .chk4
    jbe     .chk4
    ucomisd %xmm7, %xmm3
    jp      .chk4
    jbe     .chk4
    jmp     .zero

.chk4:
    ucomisd %xmm6, %xmm0
    jp      .no_tiny
    jbe     .no_tiny
    ucomisd %xmm7, %xmm6
    jp      .no_tiny
    jbe     .no_tiny
    jmp     .zero

.no_tiny:
    movq    8(%rsp), %rcx
    movsd   40(%rcx), %xmm7
    mulsd   %xmm3, %xmm7
    divsd   %xmm1, %xmm7
    sqrtsd  %xmm7, %xmm7

    movq    16(%rsp), %rdx
    movsd   40(%rdx), %xmm8
    mulsd   %xmm6, %xmm8
    divsd   %xmm4, %xmm8
    sqrtsd  %xmm8, %xmm8

    movq    8(%rsp), %rcx
    movsd   8(%rcx), %xmm9
    subsd   %xmm7, %xmm9
    movsd   %xmm9, %xmm10
    movq    16(%rsp), %rdx
    movsd   8(%rdx), %xmm9
    subsd   %xmm8, %xmm9
    minsd   %xmm9, %xmm10
    movsd   %xmm10, 40(%rsp)

    movq    8(%rsp), %rcx
    movsd   8(%rcx), %xmm9
    addsd   %xmm7, %xmm9
    movq    16(%rsp), %rdx
    movsd   8(%rdx), %xmm10
    addsd   %xmm8, %xmm10
    maxsd   %xmm10, %xmm9
    movsd   %xmm9, 48(%rsp)

    movq    8(%rsp), %rcx
    movsd   0(%rcx), %xmm1
    movsd   %xmm1, 0(%rsp)
    movsd   8(%rcx), %xmm9
    mulsd   %xmm1, %xmm9
    movsd   %xmm9, 8(%rsp)
    movsd   16(%rcx), %xmm9
    mulsd   %xmm1, %xmm9
    movsd   %xmm9, 16(%rsp)
    movsd   24(%rcx), %xmm9
    mulsd   %xmm1, %xmm9
    movsd   %xmm9, 24(%rsp)
    movsd   8(%rcx), %xmm9
    movsd   16(%rcx), %xmm10
    movsd   24(%rcx), %xmm11
    mulsd   %xmm9, %xmm9
    mulsd   %xmm10, %xmm10
    mulsd   %xmm11, %xmm11
    addsd   %xmm10, %xmm9
    addsd   %xmm11, %xmm9
    movsd   %xmm1, %xmm10
    mulsd   %xmm9, %xmm10
    movsd   $0.5, %xmm11
    mulsd   %xmm11, %xmm10
    movsd   56(%rcx), %xmm9
    addsd   %xmm9, %xmm10
    movsd   %xmm10, 32(%rsp)

    movq    16(%rsp), %rdx
    movsd   0(%rdx), %xmm4
    movsd   %xmm4, 64(%rsp)
    movsd   8(%rdx), %xmm9
    mulsd   %xmm4, %xmm9
    movsd   %xmm9, 72(%rsp)
    movsd   16(%rdx), %xmm9
    mulsd   %xmm4, %xmm9
    movsd   %xmm9, 80(%rsp)
    movsd   24(%rdx), %xmm9
    mulsd   %xmm4, %xmm9
    movsd   %xmm9, 88(%rsp)
    movsd   8(%rdx), %xmm9
    movsd   16(%rdx), %xmm10
    movsd   24(%rdx), %xmm11
    mulsd   %xmm9, %xmm9
    mulsd   %xmm10, %xmm10
    mulsd   %xmm11, %xmm11
    addsd   %xmm10, %xmm9
    addsd   %xmm11, %xmm9
    movsd   %xmm4, %xmm10
    mulsd   %xmm9, %xmm10
    movsd   $0.5, %xmm11
    mulsd   %xmm11, %xmm10
    movsd   56(%rdx), %xmm9
    addsd   %xmm9, %xmm10
    movsd   %xmm10, 96(%rsp)

    movq    8(%rsp), %rcx
    movsd   0(%rcx), %xmm1
    movsd   8(%rcx), %xmm9
    movsd   32(%rcx), %xmm10
    movsd   16(%rcx), %xmm11
    movsd   24(%rcx), %xmm12
    mulsd   %xmm1, %xmm9
    movsd   %xmm9, 104(%rsp)
    movsd   %xmm9, %xmm10
    mulsd   %xmm9, %xmm10
    movsd   32(%rcx), %xmm10
    addsd   %xmm10, %xmm10
    movsd   %xmm10, 112(%rsp)
    movsd   104(%rsp), %xmm10
    mulsd   %xmm11, %xmm10
    movsd   %xmm10, 120(%rsp)
    movsd   104(%rsp), %xmm10
    mulsd   %xmm12, %xmm10
    movsd   %xmm10, 128(%rsp)
    movsd   32(%rsp), %xmm10
    addsd   %xmm10, %xmm10
    movsd   32(%rcx), %xmm10
    addsd   %xmm10, %xmm10
    mulsd   %xmm9, %xmm10
    movsd   %xmm10, 136(%rsp)

    movq    16(%rsp), %rdx
    movsd   0(%rdx), %xmm4
    movsd   8(%rdx), %xmm9
    movsd   32(%rdx), %xmm10
    movsd   16(%rdx), %xmm11
    movsd   24(%rdx), %xmm12
    mulsd   %xmm4, %xmm9
    movsd   %xmm9, 144(%rsp)
    movsd   %xmm9, %xmm10
    mulsd   %xmm9, %xmm10
    movsd   32(%rdx), %xmm10
    addsd   %xmm10, %xmm10
    movsd   %xmm10, 152(%rsp)
    movsd   144(%rsp), %xmm10
    mulsd   %xmm11, %xmm10
    movsd   %xmm10, 160(%rsp)
    movsd   144(%rsp), %xmm10
    mulsd   %xmm12, %xmm10
    movsd   %xmm10, 168(%rsp)
    movsd   96(%rsp), %xmm10
    addsd   %xmm10, %xmm10
    movsd   32(%rdx), %xmm10
    addsd   %xmm10, %xmm10
    mulsd   %xmm9, %xmm10
    movsd   %xmm10, 176(%rsp)

    movq    184(%rsp), %r13
    testq   %r13, %r13
    jne     .hybrid_check
    jmp     .non_hybrid

.hybrid_check:
    movq    176(%rsp), %rcx
    movq    %r12, %rdx
    movsq   (%rcx,%rdx*8), %rdx
    testq   %rdx, %rdx
    jne     .hybrid_shock
    addq    $1, %r12
    movq    %r12, %rdx
    movsq   (%rcx,%rdx*8), %rdx
    testq   %rdx, %rdx
    je      .non_hybrid

.hybrid_shock:
    movsd   40(%rsp), %xmm9
    xorpd   %xmm10, %xmm10
    ucomisd %xmm10, %xmm9
    jp      .hybrid_mixed
    jge     .hybrid_mixed
    movq    24(%rsp), %rcx
    movq    104(%rsp), %rax
    movsd   104(%rsp), (%rcx)
    movsd   112(%rsp), 8(%rcx)
    movsd   120(%rsp), 16(%rcx)
    movsd   128(%rsp), 24(%rcx)
    movsd   136(%rsp), 32(%rcx)
    jmp     .next

.hybrid_mixed:
    movsd   48(%rsp), %xmm9
    xorpd   %xmm10, %xmm10
    ucomisd %xmm10, %xmm9
    jp      .hybrid_non_hybrid
    jle     .hybrid_non_hybrid
    movq    24(%rsp), %rcx
    movsd   144(%rsp), (%rcx)
    movsd   152(%rsp), 8(%rcx)
    movsd   160(%rsp), 16(%rcx)
    movsd   168(%rsp), 24(%rcx)
    movsd   176(%rsp), 32(%rcx)
    jmp     .next

.hybrid_non_hybrid:
    jmp     .non_hybrid

.non_hybrid:
    movsd   40(%rsp), %xmm9
    xorpd   %xmm10, %xmm10
    ucomisd %xmm10, %xmm9
    jp      .do_hll
    jge     .do_hll
    movq    24(%rsp), %rcx
    movsd   104(%rsp), (%rcx)
    movsd   112(%rsp), 8(%rcx)
    movsd   120(%rsp), 16(%rcx)
    movsd   128(%rsp), 24(%rcx)
    movsd   136(%rsp), 32(%rcx)
    jmp     .next

.do_hll:
    movsd   48(%rsp), %xmm9
    movsd   8(%rsp), %xmm10
    mulsd   %xmm9, %xmm10
    movq    16(%rsp), %rdx
    movsd   0(%rdx), %xmm11
    movsd   8(%rdx), %xmm12
    mulsd   %xmm12, %xmm11
    subsd   %xmm11, %xmm10
    movsd   40(%rsp), %xmm11
    movq    8(%rsp), %rcx
    movsd   8(%rcx), %xmm12
    mulsd   %xmm12, %xmm11
    subsd   %xmm11, %xmm10
    movq    8(%rsp), %rcx
    movsd   32(%rcx), %xmm11
    addsd   %xmm11, %xmm10
    movq    16(%rsp), %rdx
    movsd   32(%rdx), %xmm11
    subsd   %xmm11, %xmm10
    movsd   16(%rsp), %rdx
    movsd   0(%rdx), %xmm11
    movsd   48(%rsp), %xmm12
    subsd   %xmm12, %xmm12
    movq    16(%rsp), %rdx
    movsd   8(%rdx), %xmm12
    subsd   %xmm12, %xmm12
    mulsd   %xmm11, %xmm12
    movq    8(%rsp), %rcx
    movsd   0(%rcx), %xmm11
    movsd   40(%rsp), %xmm13
    subsd   %xmm13, %xmm13
    movq    8(%rsp), %rcx
    movsd   8(%rcx), %xmm13
    subsd   %xmm13, %xmm13
    mulsd   %xmm11, %xmm13
    subsd   %xmm13, %xmm12
    divsd   %xmm12, %xmm10

    movsd   40(%rsp), %xmm9
    movq    8(%rsp), %rcx
    movsd   8(%rcx), %xmm10
    subsd   %xmm10, %xmm9
    movsd   48(%rsp), %xmm10
    movq    16(%rsp), %rdx
    movsd   8(%rdx), %xmm11
    subsd   %xmm11, %xmm10

    movsd   %xmm10, %xmm13
    movsd   %xmm10, %xmm14
    subsd   %xmm10, %xmm13

    movsd   %xmm9, %xmm13
    subsd   %xmm13, %xmm13
    movq    8(%rsp), %rcx
    movsd   0(%rcx), %xmm13
    mulsd   %xmm13, %xmm13
    mulsd   %xmm13, %xmm13

    movsd   40(%rsp), %xmm9
    movq    8(%rsp), %rcx
    movsd   8(%rcx), %xmm10
    subsd   %xmm10, %xmm9
    movsd   %xmm10, %xmm10
    subsd   %xmm10, %xmm10
    movq    8(%rsp), %rcx
    movsd   32(%rcx), %xmm10
    addsd   %xmm10, %xmm10

    xorpd   %xmm11, %xmm11
    ucomisd %xmm11, %xmm10
    jp      .hll_left
    jge     .hll_left

    movsd   48(%rsp), %xmm9
    xorpd   %xmm11, %xmm11
    ucomisd %xmm11, %xmm9
    jp      .hll_fr
    jge     .hll_fr
    movq    24(%rsp), %rcx
    movsd   144(%rsp), (%rcx)
    movsd   152(%rsp), 8(%rcx)
    movsd   160(%rsp), 16(%rcx)
    movsd   168(%rsp), 24(%rcx)
    movsd   176(%rsp), 32(%rcx)
    jmp     .next

.hll_left:
    movsd   40(%rsp), %xmm9
    xorpd   %xmm10, %xmm10
    ucomisd %xmm10, %xmm9
    jp      .hll_fr2
    jge     .hll_fr2
    movq    24(%rsp), %rcx
    movsd   144(%rsp), (%rcx)
    movsd   152(%rsp), 8(%rcx)
    movsd   160(%rsp), 16(%rcx)
    movsd   168(%rsp), 24(%rcx)
    movsd   176(%rsp), 32(%rcx)
    jmp     .next

.hll_fr:
    movq    24(%rsp), %rcx
    movsd   144(%rsp), (%rcx)
    movsd   152(%rsp), 8(%rcx)
    movsd   160(%rsp), 16(%rcx)
    movsd   168(%rsp), 24(%rcx)
    movsd   176(%rsp), 32(%rcx)
    jmp     .next

.hll_fr2:
    movq    24(%rsp), %rcx
    movsd   144(%rsp), (%rcx)
    movsd   152(%rsp), 8(%rcx)
    movsd   160(%rsp), 16(%rcx)
    movsd   168(%rsp), 24(%rcx)
    movsd   176(%rsp), 32(%rcx)
    jmp     .next

.zero:
    movq    24(%rsp), %rcx
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%rcx)
    movsd   %xmm0, 8(%rcx)
    movsd   %xmm0, 16(%rcx)
    movsd   %xmm0, 24(%rcx)
    movsd   %xmm0, 32(%rcx)
    jmp     .next

.next:
    addl    $1, %eax
    jmp     .loop_top

.loop_end:
    addq    $208, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size spark_riemann, .-spark_riemann
