    .globl fft
    .text

fft:
    # Save non-volatile registers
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

    # If n == 1, copy x[0] to y[0]
    cmpq    $1, %r15
    jne     .L_general
    movsd   (%r13), %xmm0
    movsd   8(%r13), %xmm1
    movsd   %xmm0, (%r12)
    movsd   %xmm1, 8(%r12)
    jmp     .L_done

.L_general:
    # Step 1: bit-reversal permutation of x into y
    # Compute log2(n)
    movq    %r15, %rax
    xorl    %ebx, %ebx          # ebx = log2(n)
.L_logloop:
    shrq    %rax
    incq    %rbx
    testq   %rax, %rax
    jnz     .L_logloop
    decq    %rbx                # rbx = log2(n)

    # Bit-reversal permutation: for i=0..n-1, j = bit_reverse(i, log2n)
    xorq    %r9, %r9            # i = 0
.L_bitrev_loop:
    cmpq    %r15, %r9
    jge     .L_bitrev_done

    # Compute bit-reversed j for i (r9)
    movq    %r9, %rax
    movq    %rbx, %rcx          # log2n
    xorq    %r8, %r8            # j = 0
.L_bit_rev_inner:
    testq   %rcx, %rcx
    jz      .L_bit_rev_done
    shlq    $1, %r8
    andq    $1, %rax
    orq     %rax, %r8
    shrq    $1, %rax
    decq    %rcx
    jmp     .L_bit_rev_inner
.L_bit_rev_done:
    # Copy x[i] to y[j], complex pair (use scale 8 with index = 2*i)
    movq    %r9, %rax
    shlq    $1, %rax            # index = 2*i
    movsd   (%r13, %rax, 8), %xmm0
    movsd   8(%r13, %rax, 8), %xmm1
    movq    %r8, %rax
    shlq    $1, %rax            # index = 2*j
    movsd   %xmm0, (%r12, %rax, 8)
    movsd   %xmm1, 8(%r12, %rax, 8)

    incq    %r9
    jmp     .L_bitrev_loop
.L_bitrev_done:

    # Step 2: iterative FFT (Cooley-Tukey)
    movq    $2, %r10            # len = 2
.L_len_loop:
    cmpq    %r15, %r10
    jg      .L_done

    # step = n / len
    movq    %r15, %rax
    xorq    %rdx, %rdx
    divq    %r10
    movq    %rax, %r11

    # half_len = len >> 1
    movq    %r10, %rax
    shrq    $1, %rax
    movq    %rax, %rbp          # rbp = half_len

    # i = 0 (block start)
    xorq    %r8, %r8
.L_block_loop:
    cmpq    %r15, %r8
    jge     .L_block_done

    # j = 0
    xorq    %r9, %r9
.L_butterfly_loop:
    cmpq    %rbp, %r9
    jge     .L_butterfly_done

    # a = i + j
    movq    %r8, %rax
    addq    %r9, %rax
    movq    %rax, %rbx          # rbx = a
    # b = a + half_len
    movq    %rax, %rcx
    addq    %rbp, %rcx          # rcx = b

    # twiddle = tw[j*step]
    movq    %r9, %rax
    imulq   %r11, %rax
    shlq    $1, %rax            # double index
    movsd   (%r14, %rax, 8), %xmm4   # tw_re
    movsd   8(%r14, %rax, 8), %xmm5   # tw_im

    # load a (rbx) and b (rcx)
    movq    %rbx, %rax
    shlq    $1, %rax
    movsd   (%r12, %rax, 8), %xmm0
    movsd   8(%r12, %rax, 8), %xmm1

    movq    %rcx, %rax
    shlq    $1, %rax
    movsd   (%r12, %rax, 8), %xmm2
    movsd   8(%r12, %rax, 8), %xmm3

    # b * tw
    movapd  %xmm2, %xmm6
    mulsd   %xmm4, %xmm6        # br*tr
    movapd  %xmm3, %xmm7
    mulsd   %xmm5, %xmm7        # bi*ti
    subsd   %xmm7, %xmm6        # res_re

    movapd  %xmm2, %xmm7
    mulsd   %xmm5, %xmm7        # br*ti
    movapd  %xmm3, %xmm8
    mulsd   %xmm4, %xmm8        # bi*tr
    addsd   %xmm8, %xmm7        # res_im

    # new_a = a + res
    movapd  %xmm0, %xmm8
    addsd   %xmm6, %xmm8
    movapd  %xmm1, %xmm9
    addsd   %xmm7, %xmm9

    # new_b = a - res
    movapd  %xmm0, %xmm10
    subsd   %xmm6, %xmm10
    movapd  %xmm1, %xmm11
    subsd   %xmm7, %xmm11

    # store
    movq    %rbx, %rax
    shlq    $1, %rax
    movsd   %xmm8, (%r12, %rax, 8)
    movsd   %xmm9, 8(%r12, %rax, 8)

    movq    %rcx, %rax
    shlq    $1, %rax
    movsd   %xmm10, (%r12, %rax, 8)
    movsd   %xmm11, 8(%r12, %rax, 8)

    incq    %r9
    jmp     .L_butterfly_loop
.L_butterfly_done:

    # i += len
    addq    %r10, %r8
    jmp     .L_block_loop
.L_block_done:

    # len *= 2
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
