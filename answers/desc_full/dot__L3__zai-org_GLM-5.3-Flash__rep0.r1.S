# double dot(long n, const double *x, const double *y)
# Computes sum of x[i]*y[i] for i in [0, n).
# System V AMD64 ABI: n in rdi, x in rsi, y in rdx, result in xmm0.

    .text
    .globl dot
    .type dot, @function
dot:
    # xmm0: scalar accumulator (also the return value)
    vxorpd      %xmm0, %xmm0, %xmm0
    # ymm1: vector accumulator (4 doubles at a time)
    vxorpd      %ymm1, %ymm1, %ymm1

    # rcx = n / 4   (number of full 4-wide vector blocks)
    movq        %rdi, %rcx
    shrq        $2, %rcx
    # rax = n % 4  (remainder count, handled scalar afterwards)
    movq        %rdi, %rax
    andq        $3, %rax

    # Skip vector loop if fewer than 4 elements
    testq       %rcx, %rcx
    je          .Ltail_extract

    # ---- vector loop: 4 doubles per iteration ----
.Lvec_loop:
    vmovupd     (%rsi), %ymm2           # load 4 doubles from x
    vmulpd      (%rdx), %ymm2, %ymm2    # multiply with 4 doubles from y
    vaddpd      %ymm2, %ymm1, %ymm1     # accumulate
    addq        $32, %rsi
    addq        $32, %rdx
    decq        %rcx
    jne         .Lvec_loop

.Ltail_extract:
    # Reduce ymm1 (4 partial sums m0..m3) to a scalar in xmm0
    vextractf128 $1, %ymm1, %xmm2        # xmm2 = { m2, m3 }
    vaddpd      %xmm1, %xmm2, %xmm2      # xmm2 = { m0+m2, m1+m3 }
    vhaddpd     %xmm2, %xmm2, %xmm2      # xmm2 = { m0+m1+m2+m3, ... }
    vaddsd      %xmm2, %xmm0, %xmm0      # xmm0 += full vector sum
    vzeroupper

    # ---- scalar loop over the remaining n % 4 elements ----
    testq       %rax, %rax
    je          .Ldone
.Lscalar_loop:
    vmovsd      (%rsi), %xmm1            # x[i]
    vmulsd      (%rdx), %xmm1, %xmm1     # * y[i]
    vaddsd      %xmm1, %xmm0, %xmm0      # accumulate
    addq        $8, %rsi
    addq        $8, %rdx
    decq        %rax
    jne         .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size dot, .-dot
