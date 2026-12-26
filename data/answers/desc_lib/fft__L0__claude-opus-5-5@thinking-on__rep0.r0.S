    .text
    .globl fft
    .type fft, @function
# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y
fft:
    pushq   %rbx
    pushq   %r12

    movq    %rcx, %r8               # r8 = y

    # bits = smallest b with (1<<b) >= n
    xorl    %r9d, %r9d
.Lbits_loop:
    movl    $1, %eax
    movl    %r9d, %ecx
    shlq    %cl, %rax
    cmpq    %rdi, %rax
    jge     .Lbits_done
    incq    %r9
    jmp     .Lbits_loop
.Lbits_done:

    # bit-reversal permutation copy
    xorl    %r10d, %r10d            # i = 0
.Lbr_loop:
    cmpq    %rdi, %r10
    jge     .Lbr_done
    movq    %r10, %r11              # t = i
    xorl    %eax, %eax              # r = 0
    movq    %r9, %rcx               # count = bits
    testq   %rcx, %rcx
    jz      .Lbr_store
.Lbr_bit:
    shrq    $1, %r11                # CF = low bit of t
    adcq    %rax, %rax              # r = 2*r + bit
    decq    %rcx
    jnz     .Lbr_bit
.Lbr_store:
    shlq    $4, %rax
    movq    %r10, %r11
    shlq    $4, %r11
    movupd  (%rdx,%r11), %xmm0
    movupd  %xmm0, (%r8,%rax)
    incq    %r10
    jmp     .Lbr_loop
.Lbr_done:

    # butterfly stages
    movq    %rdi, %rcx
    shlq    $3, %rcx                # rcx = step*16 = (n/2)*16 = n*8
    shlq    $4, %rdi                # rdi = n*16 bytes
    movl    $32, %r10d              # r10 = len*16 (len = 2)
    movl    $16, %r11d              # r11 = half*16

.Lstage_loop:
    cmpq    %rdi, %r10
    ja      .Lstages_done
    movq    %r8, %rax               # s pointer
    leaq    (%r8,%rdi), %rbx        # end of y
.Ls_loop:
    cmpq    %rbx, %rax
    jae     .Ls_done
    movq    %rax, %rdx              # a pointer
    leaq    (%rax,%r11), %r12       # end of a pointers for this block
    movq    %rsi, %r9               # tw pointer
.Lj_loop:
    cmpq    %r12, %rdx
    jae     .Lj_done
    movsd   (%r9), %xmm0            # wr
    movsd   8(%r9), %xmm1           # wi
    movsd   (%rdx,%r11), %xmm2      # b0
    movsd   8(%rdx,%r11), %xmm3     # b1

    movapd  %xmm0, %xmm4
    mulsd   %xmm2, %xmm4            # wr*b0
    movapd  %xmm1, %xmm5
    mulsd   %xmm3, %xmm5            # wi*b1
    subsd   %xmm5, %xmm4            # tr

    movapd  %xmm0, %xmm6
    mulsd   %xmm3, %xmm6            # wr*b1
    movapd  %xmm1, %xmm7
    mulsd   %xmm2, %xmm7            # wi*b0
    addsd   %xmm7, %xmm6            # ti

    movsd   (%rdx), %xmm8           # a0
    movsd   8(%rdx), %xmm9          # a1

    movapd  %xmm8, %xmm10
    subsd   %xmm4, %xmm10           # a0 - tr
    movapd  %xmm9, %xmm11
    subsd   %xmm6, %xmm11           # a1 - ti
    addsd   %xmm4, %xmm8            # a0 + tr
    addsd   %xmm6, %xmm9            # a1 + ti

    movsd   %xmm10, (%rdx,%r11)
    movsd   %xmm11, 8(%rdx,%r11)
    movsd   %xmm8, (%rdx)
    movsd   %xmm9, 8(%rdx)

    addq    %rcx, %r9
    addq    $16, %rdx
    jmp     .Lj_loop
.Lj_done:
    addq    %r10, %rax
    jmp     .Ls_loop
.Ls_done:
    movq    %r10, %r11              # new half*16 = old len*16
    addq    %r10, %r10              # len *= 2
    shrq    $1, %rcx                # step /= 2
    jmp     .Lstage_loop
.Lstages_done:

    popq    %r12
    popq    %rbx
    ret
    .size fft, .-fft
    .section .note.GNU-stack,"",@progbits
