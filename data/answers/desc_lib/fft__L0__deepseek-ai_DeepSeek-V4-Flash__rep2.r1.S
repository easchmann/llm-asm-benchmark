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

    movq    %rdi, %r8            # r8 = n
    movq    %rsi, %r9            # r9 = tw
    movq    %rdx, %r10           # r10 = x
    movq    %rcx, %r11           # r11 = y

    # compute bits = number of bits in n
    xorl    %eax, %eax
    movq    %r8, %r12
    bsrq    %r12, %rax            # rax = floor(log2(n))
    incq    %rax                  # bits = floor(log2(n)) + 1 for power of 2
    movq    %rax, %r13            # r13 = bits

    # Bit-reversal permutation
    xorl    %r14d, %r14d         # i = 0
.Lperm_loop:
    cmpq    %r8, %r14
    jge     .Lperm_done
    # compute r = bit-reverse of i
    xorl    %r15d, %r15d         # r = 0
    xorl    %ebx, %ebx           # b = 0
.Lbit_loop:
    cmpq    %r13, %rbx
    jge     .Lbit_done
    movq    %r14, %rax
    movq    %rbx, %rcx
    shrq    %cl, %rax
    andq    $1, %rax
    # shift by (bits - 1 - b)
    movq    %r13, %rcx
    subq    $1, %rcx
    subq    %rbx, %rcx
    shlq    %cl, %rax
    orq     %rax, %r15
    incq    %rbx
    jmp     .Lbit_loop
.Lbit_done:
    # y[2*r] = x[2*i]; y[2*r+1] = x[2*i+1]
    movq    %r15, %rax
    shlq    $1, %rax             # 2*r
    movq    %r14, %rbx
    shlq    $1, %rbx             # 2*i
    movsd   (%r10,%rbx,8), %xmm0
    movsd   %xmm0, (%r11,%rax,8)
    movsd   8(%r10,%rbx,8), %xmm1
    movsd   %xmm1, 8(%r11,%rax,8)
    incq    %r14
    jmp     .Lperm_loop
.Lperm_done:

    # FFT stages
    movq    $2, %rbx             # len = 2
.Llen_loop:
    cmpq    %r8, %rbx
    jg      .Ldone
    movq    %rbx, %r12
    sarq    $1, %r12             # half = len/2
    
    # step = n / len
    movq    %r8, %rax
    xorl    %edx, %edx
    divq    %rbx
    movq    %rax, %r14           # r14 = step

    xorl    %r15d, %r15d         # s = 0
.Ls_loop:
    cmpq    %r8, %r15
    jge     .Ls_done
    xorl    %r13d, %r13d         # j = 0
.Lj_loop:
    cmpq    %r12, %r13
    jge     .Lj_done
    # compute tw index = 2 * j * step
    movq    %r13, %rax
    imulq   %r14, %rax
    shlq    $1, %rax             # *2 for complex
    # load tw values
    movsd   (%r9,%rax,8), %xmm2  # wr
    movsd   8(%r9,%rax,8), %xmm3 # wi
    # address a = y + 2*(s+j)
    movq    %r15, %rax
    addq    %r13, %rax
    shlq    $1, %rax
    leaq    (%r11,%rax,8), %rdi  # a pointer
    # address b = y + 2*(s+j+half)
    movq    %r15, %rax
    addq    %r13, %rax
    addq    %r12, %rax
    shlq    $1, %rax
    leaq    (%r11,%rax,8), %rsi  # b pointer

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

    incq    %r13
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
