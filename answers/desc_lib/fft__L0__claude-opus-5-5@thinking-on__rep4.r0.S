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

    # bits = log2(n)
    xorq    %r8, %r8            # bits
    movq    $1, %r9
.Lbits_loop:
    cmpq    %rdi, %r9
    jge     .Lbits_done
    shlq    $1, %r9
    incq    %r8
    jmp     .Lbits_loop
.Lbits_done:

    # bit-reversal copy
    xorq    %r10, %r10          # i
.Lrev_outer:
    cmpq    %rdi, %r10
    jge     .Lrev_done
    xorq    %r11, %r11          # r
    movq    %r10, %rax          # t
    movq    %r8, %r9            # counter
.Lrev_inner:
    testq   %r9, %r9
    jz      .Lrev_inner_done
    movq    %rax, %rbx
    andq    $1, %rbx
    shlq    $1, %r11
    orq     %rbx, %r11
    shrq    $1, %rax
    decq    %r9
    jmp     .Lrev_inner
.Lrev_inner_done:
    movq    %r10, %rax
    shlq    $4, %rax
    movupd  (%rdx,%rax), %xmm0
    movq    %r11, %rax
    shlq    $4, %rax
    movupd  %xmm0, (%rcx,%rax)
    incq    %r10
    jmp     .Lrev_outer
.Lrev_done:

    # butterfly stages
    movq    $2, %r8             # len
    movq    %rdi, %r10
    shrq    $1, %r10            # step = n/2
.Lstage:
    cmpq    %rdi, %r8
    jg      .Ldone
    movq    %r8, %r9
    shrq    $1, %r9             # half
    movq    %r9, %r13
    shlq    $4, %r13            # half*16 bytes
    movq    %r10, %r11
    shlq    $4, %r11            # tw stride bytes = step*16
    movq    %rcx, %rbx          # a pointer
    xorq    %r12, %r12          # s
.Lblock:
    cmpq    %rdi, %r12
    jge     .Lblock_done
    movq    %rsi, %r15          # tw pointer
    movq    %r9, %r14           # j counter
.Lbfly:
    movddup (%r15), %xmm0       # [wr, wr]
    movddup 8(%r15), %xmm1      # [wi, wi]
    movupd  (%rbx,%r13), %xmm2  # [b0, b1]
    movapd  %xmm2, %xmm3
    shufpd  $1, %xmm3, %xmm3    # [b1, b0]
    mulpd   %xmm2, %xmm0        # [wr*b0, wr*b1]
    mulpd   %xmm3, %xmm1        # [wi*b1, wi*b0]
    addsubpd %xmm1, %xmm0       # [tr, ti]
    movupd  (%rbx), %xmm4       # a
    movapd  %xmm4, %xmm5
    addpd   %xmm0, %xmm4        # a + t
    subpd   %xmm0, %xmm5        # a - t
    movupd  %xmm4, (%rbx)
    movupd  %xmm5, (%rbx,%r13)
    addq    $16, %rbx
    addq    %r11, %r15
    decq    %r14
    jnz     .Lbfly
    addq    %r13, %rbx          # skip upper half of block
    addq    %r8, %r12
    jmp     .Lblock
.Lblock_done:
    shlq    $1, %r8
    shrq    $1, %r10
    jmp     .Lstage
.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size fft, .-fft
    .section .note.GNU-stack,"",@progbits
