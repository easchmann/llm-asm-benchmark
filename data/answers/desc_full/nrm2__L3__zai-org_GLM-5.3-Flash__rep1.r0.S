# long double vector 2-norm:  double nrm2(long n, const double *x)
# Computes sqrt(sum_{i=0}^{n-1} x[i]^2)

    .text
    .globl  nrm2
    .type   nrm2, @function

# System V AMD64:  rdi = n (>= 1), rsi = x, return in xmm0
nrm2:
    pxor    %xmm1, %xmm1            # xmm1 = 2-lane accumulator of squares
    mov     %rdi, %rax              # rax = n
    shr     $1, %rax                # rax = number of pairs
    test    %rax, %rax
    je      .Ltail

.Lloop_pairs:
    movupd  (%rsi), %xmm0           # load two doubles (may be unaligned)
    mulpd   %xmm0, %xmm0            # square them
    addpd   %xmm0, %xmm1            # accumulate
    add     $16, %rsi
    dec     %rax
    jne     .Lloop_pairs

.Ltail:
    # reduce the two accumulator lanes
    movapd  %xmm1, %xmm2
    unpckhpd %xmm1, %xmm2           # xmm2 low qword = high qword of xmm1
    addsd   %xmm1, %xmm2            # xmm2 = sum of both lanes

    # odd element?
    test    $1, %rdi
    je      .Lfinish
    movsd   (%rsi), %xmm0           # last element
    mulsd   %xmm0, %xmm0            # square it
    addsd   %xmm0, %xmm2

.Lfinish:
    sqrtsd  %xmm2, %xmm0            # xmm0 = sqrt(sum of squares)
    ret

    .size   nrm2, .-nrm2
