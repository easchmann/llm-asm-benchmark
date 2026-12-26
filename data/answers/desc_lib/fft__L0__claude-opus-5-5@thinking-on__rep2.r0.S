    .text
    .globl fft
    .type fft, @function
# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y
fft:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rcx, %r9           # r9 = y

    # bits = smallest b with (1<<b) >= n
    xorq    %r8, %r8
.Lbits:
    movl    $1, %eax
    movl    %r8d, %ecx
    shlq    %cl, %rax
    cmpq    %rdi, %rax
    jge     .Lbits_done
    incq    %r8
    jmp     .Lbits
.Lbits_done:

    # bit-reversal permutation copy
    xorq    %r10, %r10          # i
.Lperm:
    cmpq    %rdi, %r10
    jge     .Lperm_done
    movq    %r10, %rax          # tmp = i
    xorq    %r11, %r11          # r = 0
    movq    %r8, %rcx           # count = bits
    testq   %rcx, %rcx
    jz      .Lrev_done
.Lrev:
    movq    %rax, %rbx
    andq    $1, %rbx
    shlq    $1, %r11
    orq     %rbx, %r11
    shrq    $1, %rax
    decq    %rcx
    jnz     .Lrev
.Lrev_done:
    movq    %r10, %rax
    shlq    $4, %rax
    movupd  (%rdx,%rax), %xmm0
    movq    %r11, %rax
    shlq    $4, %rax
    movupd  %xmm0, (%r9,%rax)
    incq    %r10
    jmp     .Lperm
.Lperm_done:

    # butterfly stages
    cmpq    $2, %rdi
    jl      .Ldone
    movq    $2, %r10            # len
    movq    %rdi, %r12
    shrq    $1, %r12            # step = n/2
.Llen:
    cmpq    %rdi, %r10
    jg      .Ldone
    movq    %r10, %r11
    shrq    $1, %r11            # half
    movq    %r11, %rcx
    shlq    $4, %rcx            # half in bytes
    movq    %r12, %rdx
    shlq    $4, %rdx            # twiddle stride in bytes

    xorq    %r13, %r13          # s
.Ls:
    cmpq    %rdi, %r13
    jge     .Ls_done
    movq    %r13, %rbx
    shlq    $4, %rbx
    addq    %r9, %rbx           # a = y + 2*s
    movq    %rsi, %rax          # twiddle pointer
    xorq    %r14, %r14          # j
.Lj:
    cmpq    %r11, %r14
    jge     .Lj_done
    leaq    (%rbx,%rcx), %r15   # b = a + half

    movsd   (%rax), %xmm0       # wr
    movsd   8(%rax), %xmm1      # wi
    movsd   (%r15), %xmm2       # b0
    movsd   8(%r15), %xmm3      # b1

    movapd  %xmm0, %xmm4
    mulsd   %xmm2, %xmm4        # wr*b0
    movapd  %xmm1, %xmm5
    mulsd   %xmm3, %xmm5        # wi*b1
    subsd   %xmm5, %xmm4        # tr

    movapd  %xmm0, %xmm5
    mulsd   %xmm3, %xmm5        # wr*b1
    movapd  %xmm1, %xmm6
    mulsd   %xmm2, %xmm6        # wi*b0
    addsd   %xmm6, %xmm5        # ti

    movsd   (%rbx), %xmm7       # a0
    movsd   8(%rbx), %xmm8      # a1

    movapd  %xmm7, %xmm9
    subsd   %xmm4, %xmm9
    movsd   %xmm9, (%r15)       # b0 = a0 - tr
    movapd  %xmm8, %xmm10
    subsd   %xmm5, %xmm10
    movsd   %xmm10, 8(%r15)     # b1 = a1 - ti
    addsd   %xmm4, %xmm7
    movsd   %xmm7, (%rbx)       # a0 = a0 + tr
    addsd   %xmm5, %xmm8
    movsd   %xmm8, 8(%rbx)      # a1 = a1 + ti

    addq    $16, %rbx
    addq    %rdx, %rax
    incq    %r14
    jmp     .Lj
.Lj_done:
    addq    %r10, %r13
    jmp     .Ls
.Ls_done:
    shlq    $1, %r10
    shrq    $1, %r12
    jmp     .Llen

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size fft, .-fft
    .section .note.GNU-stack,"",@progbits
