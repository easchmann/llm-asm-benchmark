    .text
    .globl  fft
    .type   fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
#
# An iterative radix-2 decimation-in-time FFT.  The input is first copied
# to y in bit-reversed order.  At a stage whose half-size is h, the twiddle
# factors are tw[j * (n/(2*h))], j = 0,...,h-1.

fft:
    cmpq    $1, %rdi
    jne     .Lfft_general

    # n == 1: y[0] = x[0]
    movupd  (%rdx), %xmm0
    movupd  %xmm0, (%rcx)
    ret

.Lfft_general:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Copy x to y in bit-reversed order.
    # r8 = input index, r9 = its bit-reversed value.
    xorl    %r8d, %r8d
    xorl    %r9d, %r9d

.Lfft_copy_loop:
    movupd  (%rdx), %xmm0
    movq    %r9, %rax
    shlq    $4, %rax                 # 16 bytes per complex number
    movupd  %xmm0, (%rcx,%rax)
    addq    $16, %rdx

    incq    %r8
    cmpq    %rdi, %r8
    jae     .Lfft_copy_done

    # Increment the bit-reversed index.
    movq    %rdi, %r10
    shrq    $1, %r10
.Lfft_reverse_loop:
    testq   %r10, %r9
    jz      .Lfft_reverse_done
    xorq    %r10, %r9
    shrq    $1, %r10
    jmp     .Lfft_reverse_loop
.Lfft_reverse_done:
    xorq    %r10, %r9
    jmp     .Lfft_copy_loop

.Lfft_copy_done:
    # r8  = h, the current half-size
    # r9  = twiddle stride, n/(2*h)
    # r14 = one-past-the-end of y
    movl    $1, %r8d
    movq    %rdi, %r9
    shrq    $1, %r9

    movq    %rdi, %r14
    shlq    $4, %r14
    addq    %rcx, %r14

.Lfft_stage:
    # r12 = byte distance between A and B in a butterfly = 16*h
    # r13 = byte stride between successive twiddle factors
    # r11 = byte size of a complete butterfly block = 32*h
    movq    %r8, %r12
    shlq    $4, %r12

    movq    %r9, %r13
    shlq    $4, %r13

    movq    %r8, %r11
    addq    %r11, %r11
    shlq    $4, %r11

    movq    %rcx, %r10              # start of current block

.Lfft_block:
    movq    %r10, %rbx              # pointer to A
    leaq    (%rbx,%r12), %rbp        # pointer to B
    movq    %rsi, %rax              # pointer to current twiddle factor
    movq    %r8, %r15               # number of butterflies in this block

.Lfft_butterfly:
    # xmm5 = A = [ar, ai]
    # xmm0 = B = [br, bi]
    # xmm1 = W = [wr, wi]
    movupd  (%rbx), %xmm5
    movupd  (%rbp), %xmm0
    movupd  (%rax), %xmm1

    # xmm2 = [br*wr, br*wi]
    movapd  %xmm0, %xmm2
    unpcklpd %xmm2, %xmm2            # [br, br]
    mulpd   %xmm1, %xmm2

    # xmm3 = [bi*wi, bi*wr]
    movapd  %xmm0, %xmm3
    unpckhpd %xmm3, %xmm3            # [bi, bi]
    movapd  %xmm1, %xmm4
    shufpd  $1, %xmm4, %xmm4         # [wi, wr]
    mulpd   %xmm4, %xmm3

    # Form T = B*W:
    # real = br*wr - bi*wi
    # imag = br*wi + bi*wr
    movapd  %xmm2, %xmm4
    subsd   %xmm3, %xmm4             # real part in low double
    unpckhpd %xmm2, %xmm2
    unpckhpd %xmm3, %xmm3
    addsd   %xmm3, %xmm2             # imaginary part in low double
    unpcklpd %xmm2, %xmm4            # xmm4 = T = [tr, ti]

    # A <- A + T, B <- A - T
    movapd  %xmm5, %xmm0
    addpd   %xmm4, %xmm5
    subpd   %xmm4, %xmm0
    movupd  %xmm5, (%rbx)
    movupd  %xmm0, (%rbp)

    addq    $16, %rbx
    addq    $16, %rbp
    addq    %r13, %rax
    decq    %r15
    jnz     .Lfft_butterfly

    addq    %r11, %r10
    cmpq    %r14, %r10
    jb      .Lfft_block

    # Advance to the next stage.  Stop after the stage with h == n/2.
    shlq    $1, %r8
    shrq    $1, %r9
    cmpq    %rdi, %r8
    jb      .Lfft_stage

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   fft, .-fft
    .section .note.GNU-stack,"",@progbits
