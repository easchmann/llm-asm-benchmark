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
    movq    %r11, %rdi
    addq    %rax, %rdi           # a pointer (in bytes, already multiplied by 8)
    # address b = y + 2*(s+j+half)
    movq    %r15, %rax
    addq    %r13, %rax
    addq    %r12, %rax
    shlq    $1, %rax
    movq    %r11, %rsi
    addq    %rax, %rsi           # b pointer

    # Load b[0], b[1]
    movsd   (%rsi), %xmm4
    movsd   8(%rsi), %xmm5
    # compute tr = wr*b[0] - wi*b[1]
    movsd   %xmm4, %xmm0
    mulsd   %xmm2, %xmm0
    movsd   %xmm5, %xmm1
    mulsd   %xmm3, %xmm1
    subsd   %xmm1, %xmm0         # tr = wr*b0 - wi*b1
    movsd   %xmm0, %xmm4         # save tr in xmm4
    
    # compute ti = wr*b[1] + wi*b[0]
    movsd   %xmm5, %xmm0
    mulsd   %xmm2, %xmm0         # wr*b1
    movsd   %xmm5, %xmm1
    mulsd   %xmm3, %xmm1         # wi*b1 (just for clarity, but we need wi*b0)
    # actually need wi*b0
    movsd   (%rsi), %xmm1
    mulsd   %xmm3, %xmm1         # wi*b0
    addsd   %xmm1, %xmm0         # ti = wr*b1 + wi*b0
    movsd   %xmm0, %xmm5         # save ti in xmm5

    # load a[0], a[1]
    movsd   (%rdi), %xmm0
    movsd   8(%rdi), %xmm1
    # b[0] = a[0] - tr ; b[1] = a[1] - ti
    movapd  %xmm0, %xmm6
    subsd   %xmm4, %xmm6
    movsd   %xmm6, (%rsi)
    movapd  %xmm1, %xmm6
    subsd   %xmm5, %xmm6
    movsd   %xmm6, 8(%rsi)
    # a[0] = a[0] + tr ; a[1] = a[1] + ti
    addsd   %xmm4, %xmm0
    movsd   %xmm0, (%rdi)
    addsd   %xmm5, %xmm1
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
