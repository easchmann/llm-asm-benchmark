    .text
    .globl dot
    .type dot, @function

# double dot(long n, const double *x, const double *y)
#   rdi = n, rsi = x, rdx = y
# Returns dot product in xmm0 (System V: return in xmm0).

dot:
    # Accumulators (2 lanes each to sum 4 doubles per iteration without shuffling).
    xorpd   %xmm2, %xmm2        # low accumulator
    xorpd   %xmm3, %xmm3        # high accumulator
    xorl    %eax, %eax          # i = 0

    # rdi = n; compute n/4*4 in rdi, n%4 in rcx.
    movq    %rdi, %rcx
    andq    $3, %rcx            # rcx = n % 4
    subq    %rcx, %rdi          # rdi = n - (n%4)

    cmpq    $4, %rdi
    jl      .do2

    # Main unrolled-by-4 loop.
.loop4:
    movupd  (%rsi,%rax,8), %xmm0        # x[i..i+1]
    movupd  16(%rsi,%rax,8), %xmm1      # x[i+2..i+3]
    movupd  (%rdx,%rax,8), %xmm4        # y[i..i+1]
    movupd  16(%rdx,%rax,8), %xmm5      # y[i+2..i+3]
    mulpd   %xmm4, %xmm0
    mulpd   %xmm5, %xmm1
    addpd   %xmm0, %xmm2
    addpd   %xmm1, %xmm3
    addq    $4, %rax
    cmpq    %rax, %rdi
    jg      .loop4

.do2:
    movq    %rcx, %r8
    shrq    $1, %r8             # r8 = (n%4)/2
    jz      .do1
    movupd  (%rsi,%rax,8), %xmm0
    movupd  (%rdx,%rax,8), %xmm4
    mulpd   %xmm4, %xmm0
    addpd   %xmm0, %xmm2
    addq    $2, %rax

.do1:
    andq    $1, %rcx
    jz      .end
    movsd   (%rsi,%rax,8), %xmm0
    movsd   (%rdx,%rax,8), %xmm4
    mulsd   %xmm4, %xmm0
    addsd   %xmm0, %xmm2

.end:
    # Horizontal sum: xmm2 = [a, b], xmm3 = [c, d]
    addpd   %xmm3, %xmm2        # xmm2 = [a+c, b+d]
    movhlps %xmm2, %xmm3        # xmm3 = [b+d, b+d]
    addsd   %xmm3, %xmm2        # xmm2 = [a+c+b+d, b+d]
    movsd   %xmm2, %xmm0
    ret

    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
