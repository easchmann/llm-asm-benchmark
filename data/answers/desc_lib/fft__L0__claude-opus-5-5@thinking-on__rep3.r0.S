    .text
    .globl  fft
    .type   fft, @function
# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y
fft:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rcx, %r13              # r13 = y
    bsfq    %rdi, %r8               # bits = log2(n), n is a power of 2 and >= 1

    # ---- bit-reversal permutation ----
    xorq    %r9, %r9                # i = 0
.Lrev:
    cmpq    %rdi, %r9
    jge     .Lrevdone
    movq    %r9, %rax               # t = i
    xorq    %r10, %r10              # r = 0
    movq    %r8, %r11               # count = bits
.Lrb:
    testq   %r11, %r11
    jz      .Lrbd
    shlq    $1, %r10
    movq    %rax, %rbx
    andq    $1, %rbx
    orq     %rbx, %r10
    shrq    $1, %rax
    decq    %r11
    jmp     .Lrb
.Lrbd:
    movq    %r9, %rax
    shlq    $4, %rax
    movupd  (%rdx,%rax), %xmm0
    shlq    $4, %r10
    movupd  %xmm0, (%r13,%r10)
    incq    %r9
    jmp     .Lrev
.Lrevdone:

    # ---- butterfly stages ----
    movq    $2, %r9                 # len = 2
    movq    $1, %r12                # log2(len)
.Llen:
    cmpq    %rdi, %r9
    jg      .Ldone
    movq    %r9, %r10
    shrq    $1, %r10                # half = len / 2
    movq    %rdi, %r11
    movl    %r12d, %ecx
    shrq    %cl, %r11               # step = n / len
    shlq    $4, %r11                # twiddle stride in bytes

    xorq    %r14, %r14              # s = 0
.Ls:
    cmpq    %rdi, %r14
    jge     .Lsdone
    movq    %rsi, %rbx              # tw pointer
    movq    %r14, %rax
    shlq    $4, %rax
    addq    %r13, %rax              # a = y + 2*s
    movq    %r10, %rdx
    shlq    $4, %rdx
    addq    %rax, %rdx              # b = a + 2*half
    xorq    %r15, %r15              # j = 0
.Lj:
    cmpq    %r10, %r15
    jge     .Ljdone
    movsd   (%rbx), %xmm0           # wr
    movsd   8(%rbx), %xmm1          # wi
    movsd   (%rdx), %xmm2           # b0
    movsd   8(%rdx), %xmm3          # b1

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

    movsd   (%rax), %xmm8           # a0
    movsd   8(%rax), %xmm9          # a1

    movapd  %xmm8, %xmm10
    subsd   %xmm4, %xmm10
    movsd   %xmm10, (%rdx)          # b0 = a0 - tr
    movapd  %xmm9, %xmm11
    subsd   %xmm6, %xmm11
    movsd   %xmm11, 8(%rdx)         # b1 = a1 - ti
    addsd   %xmm4, %xmm8
    movsd   %xmm8, (%rax)           # a0 = a0 + tr
    addsd   %xmm6, %xmm9
    movsd   %xmm9, 8(%rax)          # a1 = a1 + ti

    addq    %r11, %rbx
    addq    $16, %rax
    addq    $16, %rdx
    incq    %r15
    jmp     .Lj
.Ljdone:
    addq    %r9, %r14               # s += len
    jmp     .Ls
.Lsdone:
    shlq    $1, %r9                 # len *= 2
    incq    %r12
    jmp     .Llen

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   fft, .-fft
    .section .note.GNU-stack,"",@progbits
