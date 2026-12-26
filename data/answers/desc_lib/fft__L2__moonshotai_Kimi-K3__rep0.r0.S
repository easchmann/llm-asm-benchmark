# void fft(long n, const double *tw, const double *x, double *y)
#   rdi = n, rsi = tw, rdx = x, rcx = y
#
# Recursive decimation-in-time radix-2 FFT (out of place).
# Internal worker takes:
#   rdi = n, rsi = tw, rdx = twiddle stride (complex units),
#   rcx = x, r8 = input stride (complex units), r9 = y
# At each level the even sub-transform goes to y[0..n/2) and the odd one
# to y[n/2..n); then y[k] and y[k+n/2] are combined with twiddle tw[rdx*k].

    .text
    .p2align 4
    .globl fft
    .type fft, @function
fft:
    movq    %rcx, %r9           # r9  = y
    movq    %rdx, %rcx          # rcx = x
    movl    $1, %edx            # rdx = twiddle stride = 1
    movl    $1, %r8d            # r8  = input stride = 1
    jmp     .Lrec               # tail call

.Lrec:
    cmpq    $1, %rdi
    jne     .Lsplit
    movupd  (%rcx), %xmm0       # base case: copy one complex number
    movupd  %xmm0, (%r9)
    ret

.Lsplit:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            # keep stack 16-byte aligned at calls

    movq    %rsi, %rbp          # save: tw
    movq    %rdi, %rbx          #       n
    movq    %rdx, %r12          #       twiddle stride
    movq    %rcx, %r13          #       x
    movq    %r8,  %r14          #       input stride
    movq    %r9,  %r15          #       y

    # fft(n/2, tw, 2*tws, x, 2*xs, y)
    shrq    $1, %rdi
    addq    %rdx, %rdx
    addq    %r8,  %r8
    call    .Lrec

    # fft(n/2, tw, 2*tws, x+xs, 2*xs, y+n/2)
    movq    %rbx, %rdi
    shrq    $1, %rdi
    movq    %rbp, %rsi
    movq    %r12, %rdx
    addq    %rdx, %rdx
    movq    %r14, %rax
    shlq    $4, %rax            # xs * 16 bytes
    leaq    (%r13,%rax), %rcx
    movq    %r14, %r8
    addq    %r8,  %r8
    movq    %rbx, %rax
    shlq    $3, %rax            # (n/2 complexes) * 16 = n*8 bytes
    leaq    (%r15,%rax), %r9
    call    .Lrec

    # combine: for k in [0, n/2):
    #   w = tw[tws*k]; t = w * y[k+n/2]
    #   y[k+n/2] = y[k] - t; y[k] = y[k] + t
    movabsq $0x8000000000000000, %rax
    movq    %rax, %xmm14        # [-0.0, +0.0] sign mask
    movq    %r12, %rax
    shlq    $4, %rax            # twiddle byte stride
    movq    %rbp, %r9           # twiddle pointer
    movq    %r15, %rdx          # ya = &y[k]
    movq    %rbx, %r8
    shlq    $3, %r8
    addq    %r15, %r8           # yb = &y[k+n/2]
    movq    %rbx, %rsi
    shrq    $1, %rsi            # counter = n/2

    .p2align 4
.Lfly:
    movupd  (%r9), %xmm2        # w = [wr, wi]
    addq    %rax, %r9
    movupd  (%r8), %xmm4        # b = [br, bi]
    movapd  %xmm4, %xmm5
    unpcklpd %xmm4, %xmm4       # [br, br]
    unpckhpd %xmm5, %xmm5       # [bi, bi]
    movapd  %xmm2, %xmm3
    shufpd  $1, %xmm2, %xmm3    # [wi, wr]
    mulpd   %xmm4, %xmm2        # [wr*br, wi*br]
    mulpd   %xmm5, %xmm3        # [wi*bi, wr*bi]
    xorpd   %xmm14, %xmm3       # [-(wi*bi), wr*bi]
    addpd   %xmm3, %xmm2        # t = [wr*br - wi*bi, wi*br + wr*bi]
    movupd  (%rdx), %xmm0       # a = y[k]
    movapd  %xmm0, %xmm1
    addpd   %xmm2, %xmm0        # a + t
    subpd   %xmm2, %xmm1        # a - t
    movupd  %xmm0, (%rdx)
    movupd  %xmm1, (%r8)
    addq    $16, %rdx
    addq    $16, %r8
    decq    %rsi
    jne     .Lfly

    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size fft, .-fft

    .section .note.GNU-stack,"",@progbits
