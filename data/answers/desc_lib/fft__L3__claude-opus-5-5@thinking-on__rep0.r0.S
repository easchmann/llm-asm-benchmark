    .text
    .globl fft
    .type fft, @function
# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y
fft:
    # ---- bit-reversal permutation copy: y[rev(j)] = x[j] ----
    bsf     %rdi, %r8               # r8 = log2(n)
    xorq    %r9, %r9                # j = 0
.Lbr_loop:
    movq    %r9, %rax               # t = j
    xorq    %r10, %r10              # r = 0
    movq    %r8, %r11               # bit count
    testq   %r11, %r11
    jz      .Lbr_done
.Lbr_bits:
    shrq    $1, %rax                # CF = low bit of t
    adcq    %r10, %r10              # r = 2*r + CF
    decq    %r11
    jnz     .Lbr_bits
.Lbr_done:
    movq    %r9, %rax
    shlq    $4, %rax
    movupd  (%rdx,%rax), %xmm0
    movq    %r10, %rax
    shlq    $4, %rax
    movupd  %xmm0, (%rcx,%rax)
    incq    %r9
    cmpq    %rdi, %r9
    jb      .Lbr_loop

    # ---- iterative radix-2 butterflies ----
    movq    $1, %r8                 # half = 1
    movq    %rdi, %r9
    shrq    $1, %r9                 # stride = n/2
.Lstage:
    cmpq    %rdi, %r8
    jae     .Lend                   # half >= n -> done
    movq    %r8, %rdx
    shlq    $4, %rdx                # rdx = half*16 (byte offset)
    xorq    %r10, %r10              # start = 0
.Lblock:
    xorq    %r11, %r11              # k = 0
.Linner:
    # w = tw[k*stride]
    movq    %r11, %rax
    imulq   %r9, %rax
    shlq    $4, %rax
    movsd   (%rsi,%rax), %xmm0      # wr
    movsd   8(%rsi,%rax), %xmm1     # wi
    # pa = &y[start+k]
    leaq    (%r10,%r11), %rax
    shlq    $4, %rax
    addq    %rcx, %rax
    movsd   (%rax,%rdx), %xmm2      # br
    movsd   8(%rax,%rdx), %xmm3     # bi
    # tr = wr*br - wi*bi
    movapd  %xmm0, %xmm4
    mulsd   %xmm2, %xmm4
    movapd  %xmm1, %xmm5
    mulsd   %xmm3, %xmm5
    subsd   %xmm5, %xmm4
    # ti = wr*bi + wi*br
    mulsd   %xmm3, %xmm0
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    # real parts
    movsd   (%rax), %xmm6           # ar
    movapd  %xmm6, %xmm2
    addsd   %xmm4, %xmm6
    subsd   %xmm4, %xmm2
    movsd   %xmm6, (%rax)
    movsd   %xmm2, (%rax,%rdx)
    # imag parts
    movsd   8(%rax), %xmm7          # ai
    movapd  %xmm7, %xmm3
    addsd   %xmm0, %xmm7
    subsd   %xmm0, %xmm3
    movsd   %xmm7, 8(%rax)
    movsd   %xmm3, 8(%rax,%rdx)

    incq    %r11
    cmpq    %r8, %r11
    jb      .Linner

    leaq    (%r10,%r8,2), %r10      # start += 2*half
    cmpq    %rdi, %r10
    jb      .Lblock

    shlq    $1, %r8                 # half *= 2
    shrq    $1, %r9                 # stride /= 2
    jmp     .Lstage
.Lend:
    ret
    .size fft, .-fft
    .section .note.GNU-stack,"",@progbits
