    .text
    .globl fft
    .type fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y

fft:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15          # n
    movq    %rsi, %r14          # tw
    movq    %rdx, %r13          # x
    movq    %rcx, %r12          # y

    # Compute bits
    xorl    %eax, %eax          # bits = 0
    movq    $1, %rbx            # 1L << bits
.Lbits_loop:
    cmpq    %rbx, %r15
    jle     .Lbits_done
    incq    %rax
    shlq    $1, %rbx
    jmp     .Lbits_loop
.Lbits_done:
    movq    %rax, %r11          # bits

    # Bit-reversal permutation
    xorq    %r8, %r8            # i = 0
.Lperm_outer:
    cmpq    %r15, %r8
    jge     .Lperm_done

    # compute r = bit_reverse(i)
    xorl    %r9d, %r9d          # r = 0
    xorl    %r10d, %r10d        # b = 0
.Lbit_loop:
    cmpq    %r11, %r10
    jge     .Lbit_done
    movq    %r8, %rcx
    movq    %r10, %rdi          # shift count = b
    shrq    %cl, %rcx           # (i >> b)
    andq    $1, %rcx            # extract bit
    movq    %r11, %rax
    subq    $1, %rax
    subq    %r10, %rax          # bits-1-b
    movq    %rax, %rcx          # shift count = bits-1-b
    shlq    %cl, %rcx           # shift bit to position
    orq     %rcx, %r9
    incq    %r10
    jmp     .Lbit_loop
.Lbit_done:

    # y[2*r] = x[2*i]; y[2*r+1] = x[2*i+1]
    movq    %r8, %rcx
    shlq    $1, %rcx            # 2*i
    movq    %r9, %rdi
    shlq    $1, %rdi            # 2*r
    movsd   (%r13,%rcx,8), %xmm0
    movsd   8(%r13,%rcx,8), %xmm1
    movsd   %xmm0, (%r12,%rdi,8)
    movsd   %xmm1, 8(%r12,%rdi,8)

    incq    %r8
    jmp     .Lperm_outer
.Lperm_done:

    # FFT stages: len = 2,4,8,...,n
    movq    $2, %rbx            # len
.Lstage_loop:
    cmpq    %r15, %rbx
    jg      .Ldone

    movq    %rbx, %rax
    shrq    $1, %rax            # half = len/2
    movq    %r15, %rdx
    xorq    %rdx, %rdx
    divq    %rbx                # step = n/len (quotient in rax)
    movq    %rax, %rcx          # step

    xorq    %r8, %r8            # s = 0
.Ls_loop:
    cmpq    %r15, %r8
    jge     .Lnext_len

    movq    %rbx, %rax
    shrq    $1, %rax            # half (recompute)
    xorq    %r9, %r9            # j = 0
.Lj_loop:
    cmpq    %rax, %r9           # compare j with half
    jge     .Lnext_s

    # load tw[2*j*step] and tw[2*j*step+1]
    movq    %r9, %r10
    imulq   %rcx, %r10          # j*step
    shlq    $1, %r10            # 2*j*step
    movsd   (%r14,%r10,8), %xmm2
    movsd   8(%r14,%r10,8), %xmm3

    # a = y + 2*(s+j)
    movq    %r8, %r11
    addq    %r9, %r11
    shlq    $1, %r11
    leaq    (%r12,%r11,8), %rdi

    # b = y + 2*(s+j+half)
    movq    %r8, %r11
    addq    %r9, %r11
    movq    %rbx, %r10
    shrq    $1, %r10           # half
    addq    %r10, %r11
    shlq    $1, %r11
    leaq    (%r12,%r11,8), %rsi

    # load b[0], b[1]
    movsd   (%rsi), %xmm4
    movsd   8(%rsi), %xmm5

    # tr = wr*b0 - wi*b1 ; ti = wr*b1 + wi*b0
    movsd   %xmm2, %xmm6
    mulsd   %xmm4, %xmm6        # wr*b0
    movsd   %xmm3, %xmm7
    mulsd   %xmm5, %xmm7        # wi*b1
    subsd   %xmm7, %xmm6        # tr

    movsd   %xmm2, %xmm7
    mulsd   %xmm5, %xmm7        # wr*b1
    movsd   %xmm3, %xmm8
    mulsd   %xmm4, %xmm8        # wi*b0
    addsd   %xmm8, %xmm7        # ti

    # load a[0], a[1]
    movsd   (%rdi), %xmm4
    movsd   8(%rdi), %xmm5

    # b[0] = a0 - tr ; b[1] = a1 - ti
    movsd   %xmm4, %xmm9
    subsd   %xmm6, %xmm9
    movsd   %xmm9, (%rsi)
    movsd   %xmm5, %xmm9
    subsd   %xmm7, %xmm9
    movsd   %xmm9, 8(%rsi)

    # a[0] = a0 + tr ; a[1] = a1 + ti
    addsd   %xmm6, %xmm4
    movsd   %xmm4, (%rdi)
    addsd   %xmm7, %xmm5
    movsd   %xmm5, 8(%rdi)

    incq    %r9
    jmp     .Lj_loop
.Lnext_s:
    movq    %rbx, %rax
    addq    %rax, %r8           # s += len
    jmp     .Ls_loop

.Lnext_len:
    shlq    $1, %rbx            # len *= 2
    jmp     .Lstage_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size fft, .-fft
