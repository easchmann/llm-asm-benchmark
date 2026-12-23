# double dot(long n, const double *x, const double *y)
# System V AMD64: n -> rdi, x -> rsi, y -> rdx, return in xmm0
# Uses AVX (vmovupd/vmulpd/vaddpd), no AVX-512, no calls.

    .text
    .globl  dot
    .type   dot, @function
dot:
    # acc0 = ymm0 (4 doubles), acc1 = ymm3 (4 doubles), both zeroed
    vxorpd  %xmm0, %xmm0, %xmm0          # zeroing via VEX clears upper bits of ymm0
    vxorpd  %xmm3, %xmm3, %xmm3          # zeroing via VEX clears upper bits of ymm3
    movq    %rdi, %rcx                   # rcx = remaining element count

    # ---- main loop: process 8 doubles per iteration (2 x 4-wide) ----
.Lloop8:
    cmpq    $8, %rcx
    jl      .Ltail
    vmovupd   (%rsi), %ymm1
    vmovupd   (%rdx), %ymm2
    vmulpd    %ymm1, %ymm2, %ymm1
    vaddpd    %ymm1, %ymm0, %ymm0
    vmovupd   32(%rsi), %ymm1
    vmovupd   32(%rdx), %ymm2
    vmulpd    %ymm1, %ymm2, %ymm1
    vaddpd    %ymm1, %ymm3, %ymm3
    addq    $64, %rsi
    addq    $64, %rdx
    subq    $8, %rcx
    jmp     .Lloop8

.Ltail:
    # combine the two vector accumulators
    vaddpd  %ymm3, %ymm0, %ymm0

    # ---- scalar loop for remaining 1..7 elements ----
.Lloop1:
    testq   %rcx, %rcx
    jle     .Lreduce
    vmovsd  (%rsi), %xmm1
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    subq    $1, %rcx
    jmp     .Lloop1

.Lreduce:
    # horizontal add of the 4 lanes in ymm0/xmm0
    vextractf128 $1, %ymm0, %xmm1        # xmm1 = [a2, a3]
    vaddpd  %xmm1, %xmm0, %xmm0          # xmm0 = [a0+a2, a1+a3]
    vpermilpd $1, %xmm0, %xmm1           # xmm1 = [a1+a3, a0+a2]
    vaddsd  %xmm1, %xmm0, %xmm0          # xmm0 = (a0+a2) + (a1+a3)

    vzeroupper
    ret

    .size dot, .-dot
