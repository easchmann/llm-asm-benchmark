    .text
    .globl nrm2
    .type nrm2, @function
    .size nrm2, .-nrm2

nrm2:
    # nrm2(long n, const double *x)
    # rdi = n, rsi = x
    # Returns: xmm0 = sqrt(sum_{i=0}^{n-1} x[i]^2)
    # n >= 1

    testq   %rdi, %rdi
    jle     .Lzero

    movq    %rdi, %rcx            # rcx = n
    movq    %rsi, %rdx            # rdx = pointer to x[0]

    vxorpd  %xmm0, %xmm0, %xmm0  # xmm0 = [0, 0] accumulator

    # --- Vector loop: 2 doubles per iteration ---
    movq    %rcx, %r8
    shrq    $1, %r8               # r8 = n / 2
    jz      .Lscalar

.Lvec:
    vmovupd 0(%rdx), %xmm1
    vmulpd  %xmm1, %xmm1, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    addq    $16, %rdx
    decq    %r8
    jg      .Lvec

    # --- Scalar epilogue: handle the extra element when n is odd ---
.Lscalar:
    testq   $1, %rcx
    jz      .Lhsum

    vmovsd  0(%rdx), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0

    # --- Horizontal sum: [a, b] -> a+b ---
.Lhsum:
    vshufpd $0x1, %xmm0, %xmm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0

    vsqrtsd %xmm0, %xmm0
    ret

.Lzero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret
