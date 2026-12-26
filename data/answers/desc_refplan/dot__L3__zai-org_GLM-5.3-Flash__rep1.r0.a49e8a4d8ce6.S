# double dot(long n, const double *x, const double *y)
# System V AMD64: n in rdi, x in rsi, y in rdx, result in xmm0.

    .text
    .globl dot
    .type dot, @function
dot:
    # rcx = element index i, rax = n & -4 (largest multiple of 4 <= n)
    xorl    %ecx, %ecx
    movq    %rdi, %rax
    andq    $-4, %rax

    # clear the 4-lane vector accumulator
    vxorpd  %ymm0, %ymm0, %ymm0

    # ---- vector loop: process 4 doubles at a time ----
.Lvec_loop:
    cmpq    %rax, %rcx
    jae     .Lreduce
    vmovupd (%rsi,%rcx,8), %ymm1      # x[i..i+3]
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rcx
    jmp     .Lvec_loop

    # ---- horizontal reduction of the 4 partial sums into xmm0 ----
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1     # upper two partial sums
    vaddpd  %xmm1, %xmm0, %xmm0       # fold into lower two lanes
    unpckhpd %xmm0, %xmm0             # high lane of xmm0 into low lane
    vaddsd  %xmm0, %xmm0, %xmm0       # final scalar sum in xmm0

    # ---- scalar loop: handle the remaining n mod 4 elements ----
.Lscalar_loop:
    cmpq    %rdi, %rcx
    jae     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm1      # x[i]
    vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper                        # keep xmm0 as return value
    ret
    .size dot, .-dot
