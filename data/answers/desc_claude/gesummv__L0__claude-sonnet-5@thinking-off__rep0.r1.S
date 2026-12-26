.globl gesummv
.text
gesummv:
    # args: n=rdi, alpha=xmm0, beta=xmm1, A=rsi, B=rdx, tmp=rcx, x=r8, y=r9
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %r12
    pushq   %r13
    pushq   %r14

    # save alpha/beta into xmm registers that won't be clobbered
    movsd   %xmm0, %xmm14
    movsd   %xmm1, %xmm15

    xorq    %r10, %r10        # i = 0
.Louter:
    xorpd   %xmm2, %xmm2      # tmp_i accumulator
    xorpd   %xmm3, %xmm3      # y_i accumulator
    xorq    %r11, %r11        # j = 0

    movq    %r10, %rax
    imulq   %rdi, %rax        # i*n
    leaq    (%rsi,%rax,8), %r12   # A + i*n  (pointer to row i of A)
    leaq    (%rdx,%rax,8), %r13   # B + i*n  (pointer to row i of B)

    movq    %rdi, %r14
    andq    $-4, %r14         # n rounded down to multiple of 4

    xorpd   %xmm4, %xmm4
    xorpd   %xmm5, %xmm5

    cmpq    $4, %rdi
    jl      .Linner_tail_setup

.Linner_vec:
    cmpq    %r14, %r11
    jge     .Linner_tail_setup

    movupd  (%r12,%r11,8), %xmm6
    movupd  (%r13,%r11,8), %xmm7
    movupd  (%r8,%r11,8), %xmm8

    mulpd   %xmm8, %xmm6
    addpd   %xmm6, %xmm2

    mulpd   %xmm8, %xmm7
    addpd   %xmm7, %xmm3

    movupd  16(%r12,%r11,8), %xmm9
    movupd  16(%r13,%r11,8), %xmm10
    movupd  16(%r8,%r11,8), %xmm11

    mulpd   %xmm11, %xmm9
    addpd   %xmm9, %xmm4

    mulpd   %xmm11, %xmm10
    addpd   %xmm10, %xmm5

    addq    $4, %r11
    jmp     .Linner_vec

.Linner_tail_setup:
    # combine partial vector sums
    addpd   %xmm4, %xmm2
    addpd   %xmm5, %xmm3

    # horizontal sum of xmm2 -> scalar in xmm2
    haddpd  %xmm2, %xmm2
    haddpd  %xmm3, %xmm3

.Linner_tail:
    cmpq    %rdi, %r11
    jge     .Linner_done

    movsd   (%r12,%r11,8), %xmm6
    movsd   (%r8,%r11,8), %xmm8
    mulsd   %xmm8, %xmm6
    addsd   %xmm6, %xmm2

    movsd   (%r13,%r11,8), %xmm7
    mulsd   %xmm8, %xmm7
    addsd   %xmm7, %xmm3

    incq    %r11
    jmp     .Linner_tail

.Linner_done:
    movsd   %xmm2, (%rcx,%r10,8)   # tmp[i] = tmp_i (not strictly required but fine)

    # y[i] = alpha*tmp_i + beta*y_i
    movsd   %xmm2, %xmm0
    mulsd   %xmm14, %xmm0
    movsd   %xmm3, %xmm1
    mulsd   %xmm15, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r9,%r10,8)

    incq    %r10
    cmpq    %rdi, %r10
    jl      .Louter

    popq    %r14
    popq    %r13
    popq    %r12
    ret

.Ldone:
    ret
