# double dot(long n, const double *x, const double *y)
# Computes the dot product of two double-precision vectors of length n.
# Uses SSE2 packed double arithmetic, 2 doubles per iteration.
    .text
    .globl  dot
    .type   dot, @function
dot:
    # %rdi = n, %rsi = x, %rdx = y
    xorl    %eax, %eax              # i = 0
    xorpd   %xmm0, %xmm0            # packed accumulator = {0.0, 0.0}

    movq    %rdi, %r8
    andq    $-2, %r8                # number of elements to process pairwise
    testq   %r8, %r8
    je      .Lscalar                # no full pairs, go straight to remainder

.Lvloop:
    movupd  (%rsi,%rax,8), %xmm1    # x[i], x[i+1]
    movupd  (%rdx,%rax,8), %xmm2    # y[i], y[i+1]
    mulpd   %xmm2, %xmm1            # x[i]*y[i], x[i+1]*y[i+1]
    addpd   %xmm1, %xmm0            # accumulate
    addq    $2, %rax
    cmpq    %r8, %rax
    jb      .Lvloop

    # horizontal reduction of the two partial sums
    movapd  %xmm0, %xmm1
    unpckhpd %xmm0, %xmm1           # xmm1 low lane = high partial sum
    addsd   %xmm1, %xmm0            # xmm0 low lane = lo + hi

.Lscalar:
    # handle remaining scalar elements (n - r8 of them)
    cmpq    %rdi, %rax
    jae     .Ldone
.Lsloop:
    movsd   (%rsi,%rax,8), %xmm1
    mulsd   (%rdx,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lsloop

.Ldone:
    # result already in xmm0 (low double)
    ret
    .size   dot, .-dot
