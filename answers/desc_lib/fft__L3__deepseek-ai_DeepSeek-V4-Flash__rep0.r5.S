    .globl fft
    .text

fft:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15          # r15 = n
    movq    %rsi, %r14          # r14 = tw
    movq    %rdx, %r13          # r13 = x
    movq    %rcx, %r12          # r12 = y

    # n == 1
    cmpq    $1, %r15
    jne     .L_general
    movsd   (%r13), %xmm0
    movsd   8(%r13), %xmm1
    movsd   %xmm0, (%r12)
    movsd   %xmm1, 8(%r12)
    jmp     .L_done

.L_general:
    # compute log2(n) -> rbx
    movq    %r15, %rax
    xorl    %ebx, %ebx
.L_logloop:
    shrq    %rax
    incq    %rbx
    testq   %rax, %rax
    jnz     .L_logloop
    decq    %rbx                # rbx = log2(n)

    # bit-reversal permutation
    xorq    %r9, %r9            # i = 0
.L_bitrev_loop:
    cmpq    %r15, %r9
    jge     .L_bitrev_done

    # compute j = bit_reverse(i, log2n)
    movq    %r9, %rax
    movq    %rbx, %rcx
    xorq    %r8, %r8
.L_bit_rev_inner:
    testq   %rcx, %rcx
    jz      .L_bit_rev_done_inner
    shlq    $1, %r8
    movq    %rax, %rdx
    andq    $1, %rdx
    orq     %rdx, %r8
    shrq    $1, %rax
    decq    %rcx
    jmp     .L_bit_rev_inner
.L_bit_rev_done_inner:

    # copy x[i] -> y[j]
    movq    %r9, %rax
    shlq    $1, %rax
    movsd   (%r13, %rax, 8), %xmm0
    movsd   8(%r13, %rax, 8), %xmm1
    movq    %r8, %rax
    shlq    $1, %rax
    movsd   %xmm0, (%r12, %rax, 8)
    movsd   %xmm1, 8(%r12, %rax, 8)

    incq    %r9
    jmp     .L_bitrev_loop
.L_bitrev_done:

    # iterative FFT
    movq    $2, %r10            # len = 2
.L_len_loop:
    cmpq    %r15, %r10
    jg      .L_done

    # step = n / len
    movq    %r15, %rax
    xorq    %rdx, %rdx
    divq    %r10
    movq    %rax, %r11

    # half_len = len / 2
    movq    %r10, %rax
    shrq    $1, %rax
    movq    %rax, %rbp

    xorq    %r8, %r8            # block start
.L_block_loop:
    cmpq    %r15, %r8
    jge     .L_block_done

    xorq    %r9, %r9            # j within block
.L_butterfly_loop:
    cmpq    %rbp, %r9
    jge     .L_butterfly_done

    # a = i + j
    movq    %r8, %rax
    addq    %r9, %rax
    movq    %rax, %rbx
    # b = a + half_len
    movq    %rax, %rcx
    addq    %rbp, %rcx

    # twiddle index = j * step
    movq    %r9, %rax
    imulq   %r11, %rax
    shlq    $1, %rax
    movsd   (%r14, %rax, 8), %xmm4   # tw_re
    movsd   8(%r14, %rax, 8), %xmm5   # tw_im

    # load a (rbx), b (rcx)
    movq    %rbx, %rax
    shlq    $1, %rax
    movsd   (%r12, %rax, 8), %xmm0   # a_re
    movsd   8(%r12, %rax, 8), %xmm1   # a_im

    movq    %rcx, %rax
    shlq    $1, %rax
    movsd   (%r12, %rax, 8), %xmm2   # b_re
    movsd   8(%r12, %rax, 8), %xmm3   # b_im

    # b * tw
    movapd  %xmm2, %xmm6
    mulsd   %xmm4, %xmm6        # b_re*tw_re
    movapd  %xmm3, %xmm7
    mulsd   %xmm5, %xmm7        # b_im*tw_im
    subsd   %xmm7, %xmm6        # t_re

    movapd  %xmm2, %xmm7
    mulsd   %xmm5, %xmm7        # b_re*tw_im
    movapd  %xmm3, %xmm8
    mulsd   %xmm4, %xmm8        # b_im*tw_re
    addsd   %xmm8, %xmm7        # t_im

    # new_a = a + t
    movapd  %xmm0, %xmm8
    addsd   %xmm6, %xmm8        # ya_re
    movapd  %xmm1, %xmm9
    addsd   %xmm7, %xmm9        # ya_im

    # new_b = a - t
    movapd  %xmm0, %xmm10
    subsd   %xmm6, %xmm10       # yb_re
    movapd  %xmm1, %xmm11
    subsd   %xmm7, %xmm11       # yb_im

    # store a
    movq    %rbx, %rax
    shlq    $1, %rax
    movsd   %xmm8, (%r12, %rax, 8)
    movsd   %xmm9, 8(%r12, %rax, 8)

    # store b
    movq    %rcx, %rax
    shlq    $1, %rax
    movsd   %xmm10, (%r12, %rax, 8)
    movsd   %xmm11, 8(%r12, %rax, 8)

    incq    %r9
    jmp     .L_butterfly_loop
.L_butterfly_done:

    addq    %r10, %r8
    jmp     .L_block_loop
.L_block_done:

    shlq    $1, %r10
    jmp     .L_len_loop

.L_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
