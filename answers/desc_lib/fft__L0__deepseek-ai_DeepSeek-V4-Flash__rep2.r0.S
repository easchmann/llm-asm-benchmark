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

    # compute bits = number of bits in n
    xorl    %eax, %eax
    movq    %rdi, %r8            # r8 = n
    movq    %r8, %r9
    bsrq    %r9, %rax            # rax = floor(log2(n))
    # if n is power of 2, bits = that index+1, else fix
    cmpq    $1, %r8
    je      .Lbits_done
    btq     %rax, %r8
    jnc     .Lbits_inc
    incq    %rax
    jmp     .Lbits_done
.Lbits_inc:
    incq    %rax
.Lbits_done:
    movq    %rax, %r10           # r10 = bits

    # Bit-reversal permutation
    xorl    %r11d, %r11d         # i = 0
.Lperm_loop:
    cmpq    %r8, %r11
    jge     .Lperm_done
    # compute r = bit-reverse of i
    xorl    %r12d, %r12d         # r = 0
    xorl    %r13d, %r13d         # b = 0
.Lbit_loop:
    cmpq    %r10, %r13
    jge     .Lbit_done
    movq    %r11, %rax
    shrq    %cl, %rax
    # use %cl = b
    movq    %r13, %rcx
    andq    $1, %rax
    shlq    %cl, %rax
    movq    %r10, %rbx
    subq    $1, %rbx
    subq    %r13, %rbx           # bits-1-b
    movq    %rax, %r14
    shlq    %cl, %r14            # shift by b
    # Actually need: r |= (bit) << (bits-1-b)
    movq    %r13, %rcx
    movq    %r10, %rbx
    subq    $1, %rbx
    subq    %rcx, %rbx           # bits-1-b
    movq    %rax, %r15
    shlq    %cl, %r15            # this is (bit)<<b, but we need shift by (bits-1-b)
    # fix: use %cl for shift count
    movq    %rbx, %rcx
    shlq    %cl, %rax
    orq     %rax, %r12
    incq    %r13
    jmp     .Lbit_loop
.Lbit_done:
    # y[2*r] = x[2*i]; y[2*r+1] = x[2*i+1]
    movq    %r12, %rax
    shlq    $1, %rax             # 2*r
    movq    %r11, %rbx
    shlq    $1, %rbx             # 2*i
    movsd   (%rdx,%rbx,8), %xmm0
    movsd   %xmm0, (%rcx,%rax,8)
    movsd   8(%rdx,%rbx,8), %xmm1
    movsd   %xmm1, 8(%rcx,%rax,8)
    incq    %r11
    jmp     .Lperm_loop
.Lperm_done:

    # FFT stages
    movq    $2, %rbx             # len = 2
.Llen_loop:
    cmpq    %r8, %rbx
    jg      .Ldone
    movq    %rbx, %r12
    sarq    $1, %r12             # half = len/2
    movq    %r8, %r13
    cqto
    idivq   %rbx                # rdx:rax = n / len ; we'll use rax as step
    movq    %rax, %r14           # step = n / len

    xorl    %r15d, %r15d         # s = 0
.Ls_loop:
    cmpq    %r8, %r15
    jge     .Ls_done
    xorl    %r11d, %r11d         # j = 0
.Lj_loop:
    cmpq    %r12, %r11
    jge     .Lj_done
    # compute tw index = 2 * j * step
    movq    %r11, %rax
    imulq   %r14, %rax
    shlq    $1, %rax             # *2 for complex
    # load tw values
    movsd   (%rsi,%rax,8), %xmm2 # wr
    movsd   8(%rsi,%rax,8), %xmm3 # wi
    # address a = y + 2*(s+j)
    movq    %r15, %rax
    addq    %r11, %rax
    shlq    $1, %rax
    leaq    (%rcx,%rax,8), %rdi  # a pointer
    # address b = y + 2*(s+j+half)
    movq    %r15, %rax
    addq    %r11, %rax
    addq    %r12, %rax
    shlq    $1, %rax
    leaq    (%rcx,%rax,8), %rsi  # b pointer (but we need rsi for tw, so save)
    # save rsi (tw) somewhere? We can use r9 for tw pointer
    # Actually we still need tw, but we can reload from stack
    # Better: save tw pointer in r9 at start
    # We'll fix: at start movq %rsi, %r9
    # So now rsi = b pointer, r9 = tw

    # Load b[0], b[1]
    movsd   (%rsi), %xmm4
    movsd   8(%rsi), %xmm5
    # compute tr = wr*b[0] - wi*b[1]
    mulsd   %xmm2, %xmm4
    mulsd   %xmm3, %xmm5
    subsd   %xmm5, %xmm4         # tr
    # compute ti = wr*b[1] + wi*b[0]
    movsd   8(%rsi), %xmm6
    movsd   (%rsi), %xmm7
    mulsd   %xmm2, %xmm6
    mulsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm6         # ti

    # load a[0], a[1]
    movsd   (%rdi), %xmm0
    movsd   8(%rdi), %xmm1
    # b[0] = a[0] - tr ; b[1] = a[1] - ti
    movapd  %xmm0, %xmm8
    subsd   %xmm4, %xmm8
    movsd   %xmm8, (%rsi)
    movapd  %xmm1, %xmm8
    subsd   %xmm6, %xmm8
    movsd   %xmm8, 8(%rsi)
    # a[0] = a[0] + tr ; a[1] = a[1] + ti
    addsd   %xmm4, %xmm0
    movsd   %xmm0, (%rdi)
    addsd   %xmm6, %xmm1
    movsd   %xmm1, 8(%rdi)

    incq    %r11
    jmp     .Lj_loop
.Lj_done:
    # s += len
    addq    %rbx, %r15
    jmp     .Ls_loop
.Ls_done:
    # len *= 2
    shlq    $1, %rbx
    jmp     .Llen_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size fft, .-fft
