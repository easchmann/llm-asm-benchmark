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

    # bits = floor(log2(n))
    movq    %rdi, %r15          # n
    xorl    %eax, %eax
    movq    $1, %rbx
.Lbits_loop:
    cmpq    %rbx, %r15
    jle     .Lbits_done
    incq    %rax
    shlq    $1, %rbx
    jmp     .Lbits_loop
.Lbits_done:
    movq    %rax, %r14          # bits

    # Bit-reversal permutation
    xorq    %r8, %r8            # i = 0
.Lperm_outer:
    cmpq    %r15, %r8
    jge     .Lperm_done

    # compute r = bit_reverse(i)
    xorl    %r9d, %r9d          # r = 0
    xorl    %r10d, %r10d        # b = 0
.Lbit_loop:
    cmpq    %r14, %r10
    jge     .Lbit_done
    movq    %r8, %r11
    shrq    %cl, %r11           # (i >> b)
    andq    $1, %r11
    movq    %r14, %r12
    subq    $1, %r12
    subq    %r10, %r12          # bits-1-b
    shlq    %cl, %r11           # shift left by (bits-1-b)  -- cl holds b, need to adjust
    # Actually fix: do manually
    movq    %r8, %r11
    shrq    %r10, %r11
    andq    $1, %r11
    movq    %r14, %r12
    subq    $1, %r12
    subq    %r10, %r12
    shlq    %r12, %r11
    orq     %r11, %r9
    incq    %r10
    jmp     .Lbit_loop
.Lbit_done:

    # y[2*r] = x[2*i]; y[2*r+1] = x[2*i+1]
    movq    %r8, %r11
    shlq    $1, %r11           # 2*i
    movq    %r9, %r12
    shlq    $1, %r12           # 2*r
    movsd   (%rdx,%r11,8), %xmm0
    movsd   8(%rdx,%r11,8), %xmm1
    movsd   %xmm0, (%rcx,%r12,8)
    movsd   %xmm1, 8(%rcx,%r12,8)

    incq    %r8
    jmp     .Lperm_outer
.Lperm_done:

    # FFT stages: len = 2,4,8,...,n
    movq    $2, %r13            # len
.Lstage_loop:
    cmpq    %r15, %r13
    jg      .Ldone

    movq    %r13, %rax
    shrq    $1, %rax            # half = len/2
    movq    %r15, %rbx
    xorq    %rdx, %rdx
    divq    %r13               # step = n/len (quotient in rax)
    movq    %rax, %r12         # step

    xorq    %r8, %r8            # s = 0
.Ls_loop:
    cmpq    %r15, %r8
    jge     .Lnext_len

    xorq    %r9, %r9            # j = 0
.Lj_loop:
    cmpq    %rax, %r9           # compare j with half (rax)
    jge     .Lnext_s

    # load tw[2*j*step] and tw[2*j*step+1]
    movq    %r9, %r10
    imulq   %r12, %r10          # j*step
    shlq    $1, %r10            # 2*j*step
    movsd   (%rsi,%r10,8), %xmm2
    movsd   8(%rsi,%r10,8), %xmm3

    # a = y + 2*(s+j)
    movq    %r8, %r11
    addq    %r9, %r11
    shlq    $1, %r11
    leaq    (%rcx,%r11,8), %rax   # a

    # b = y + 2*(s+j+half)
    movq    %r8, %r11
    addq    %r9, %r11
    addq    %r13, %r11           # add len (since half is len/2)
    subq    %rax, %r11           # adjust? Actually need +half
    # Better: compute s+j+half
    movq    %r8, %r11
    addq    %r9, %r11
    movq    %r13, %rbx
    shrq    $1, %rbx
    addq    %rbx, %r11
    shlq    $1, %r11
    leaq    (%rcx,%r11,8), %rbx  # b

    # load b[0], b[1]
    movsd   (%rbx), %xmm4
    movsd   8(%rbx), %xmm5

    # tr = wr*b0 - wi*b1 ; ti = wr*b1 + wi*b0
    movsd   %xmm2, %xmm6
    mulsd   %xmm4, %xmm6         # wr*b0
    movsd   %xmm3, %xmm7
    mulsd   %xmm5, %xmm7         # wi*b1
    subsd   %xmm7, %xmm6         # tr

    movsd   %xmm2, %xmm7
    mulsd   %xmm5, %xmm7         # wr*b1
    movsd   %xmm3, %xmm8
    mulsd   %xmm4, %xmm8         # wi*b0
    addsd   %xmm8, %xmm7         # ti

    # load a[0], a[1]
    movsd   (%rax), %xmm4
    movsd   8(%rax), %xmm5

    # b[0] = a0 - tr ; b[1] = a1 - ti
    movsd   %xmm4, %xmm9
    subsd   %xmm6, %xmm9
    movsd   %xmm9, (%rbx)
    movsd   %xmm5, %xmm9
    subsd   %xmm7, %xmm9
    movsd   %xmm9, 8(%rbx)

    # a[0] = a0 + tr ; a[1] = a1 + ti
    addsd   %xmm6, %xmm4
    movsd   %xmm4, (%rax)
    addsd   %xmm7, %xmm5
    movsd   %xmm5, 8(%rax)

    incq    %r9
    jmp     .Lj_loop
.Lnext_s:
    movq    %r13, %rax
    addq    %rax, %r8           # s += len
    jmp     .Ls_loop

.Lnext_len:
    shlq    $1, %r13            # len *= 2
    jmp     .Lstage_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %r10
    popq    %rbx
    popq    %rbp
    ret
    .size fft, .-fft
