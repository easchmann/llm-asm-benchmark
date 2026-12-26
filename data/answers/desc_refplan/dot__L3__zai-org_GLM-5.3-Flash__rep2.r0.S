# double dot(long n, const double *x, const double *y)
# System V AMD64: n -> rdi, x -> rsi, y -> rdx, result -> xmm0
# Uses AVX (no FMA), 256-bit accumulator with 4 partial sums.

    .text
    .globl dot
    .type  dot, @function
dot:
    # rax = n & -4  (largest multiple of 4 <= n)
    movq    %rdi, %rax
    andq    $-4, %rax

    vpxor   %ymm0, %ymm0, %ymm0        # vector accumulator (4 lanes)

    # ---- vector loop: i = 0 .. rax-1 step 4 ----
    xorq    %rcx, %rcx
.Lvec:
    cmpq    %rax, %rcx
    jae     .Lreduce
    vmovupd (%rsi,%rcx,8), %ymm1       # x[i..i+3]
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1 # * y[i..i+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rcx
    jmp     .Lvec

.Lreduce:
    # fold the 4 lanes into a single scalar in xmm0's low lane
    vextractf128 $1, %ymm0, %xmm1      # upper two lanes
    vaddpd  %xmm1, %xmm0, %xmm0        # lower + upper
    vunpckhpd %xmm0, %xmm0, %xmm1      # high lane -> low lane
    vaddsd  %xmm1, %xmm0, %xmm0

    # ---- scalar tail: i = rax .. n-1 ----
    movq    %rax, %rcx
.Ltail:
    cmpq    %rdi, %rcx
    jae     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm1       # x[i]
    vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1 # * y[i]
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .Ltail

.Ldone:
    vzeroupper                          # xmm0 (return value) is untouched
    ret

    .size dot, .-dot
