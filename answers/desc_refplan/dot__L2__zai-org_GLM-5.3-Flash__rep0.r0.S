# double dot(long n, const double *x, const double *y)
# System V AMD64: n -> rdi, x -> rsi, y -> rdx, result -> xmm0
# AVX (256-bit, no FMA), no AVX-512, no calls.

    .text
    .globl dot
    .type  dot, @function
dot:
    # ymm0 = vector accumulator, cleared
    vxorpd  %ymm0, %ymm0, %ymm0

    # rax = n & -4 (largest multiple of 4 not exceeding n)
    movq    %rdi, %rax
    andq    $-4, %rax

    # rcx = element index i = 0
    xorl    %ecx, %ecx

    # vector loop: while (i < n & -4)
    jmp     .Lvec_check
.Lvec_loop:
    vmovupd (%rsi,%rcx,8), %ymm1        # x[i..i+3]
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1 # * y[i..i+3]
    vaddpd  %ymm1, %ymm0, %ymm0         # accumulate in 4 lanes
    addq    $4, %rcx
.Lvec_check:
    cmpq    %rax, %rcx
    jb      .Lvec_loop

    # horizontal reduction of ymm0 -> xmm0 (lowest lane)
    vextractf128 $1, %ymm0, %xmm1       # upper 128 bits of accumulator
    vaddpd  %xmm1, %xmm0, %xmm0         # xmm0 = lanes 0+1, 2+3
    vunpckhpd %xmm0, %xmm0, %xmm1       # xmm1 = high lane of xmm0
    vaddsd  %xmm1, %xmm0, %xmm0         # xmm0 = total sum (or 0.0 if no vector loop)

    # scalar loop: remaining n mod 4 elements (or all of them if n < 4)
    jmp     .Lscal_check
.Lscal_loop:
    vmovsd  (%rsi,%rcx,8), %xmm1        # x[i]
    vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1 # * y[i]
    vaddsd  %xmm1, %xmm0, %xmm0         # xmm0 += product
    incq    %rcx
.Lscal_check:
    cmpq    %rdi, %rcx
    jb      .Lscal_loop

    vzeroupper
    ret
    .size dot, .-dot
