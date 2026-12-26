    .text
    .globl  nrm2
    .type   nrm2, @function

# double nrm2(long n, const double *x)
# rdi = n, rsi = x  ->  xmm0 = sqrt(sum of x[i]^2)
#
# Strategy: process 8 doubles per iteration with two independent 4-lane
# AVX accumulators, handle the remaining n % 8 elements scalar-wise, then
# do a full horizontal reduction and take the square root.

nrm2:
    xor         %eax, %eax
    vxorpd      %ymm0, %ymm0, %ymm0        # accumulator A (4 lanes)
    vxorpd      %ymm1, %ymm1, %ymm1        # accumulator B (4 lanes)

    # number of full 8-double blocks
    mov         %rdi, %rax
    shr         $3, %rax
    test        %rax, %rax
    je          .Ltail                      # no full blocks: scalar only

    mov         %rax, %rcx                  # block counter
.Lloop8:
    vmovupd     0(%rsi), %ymm2
    vmulpd      %ymm2, %ymm2, %ymm2
    vaddpd      %ymm2, %ymm0, %ymm0

    vmovupd     32(%rsi), %ymm2
    vmulpd      %ymm2, %ymm2, %ymm2
    vaddpd      %ymm2, %ymm1, %ymm1

    add         $64, %rsi
    sub         $1, %rcx
    jnz         .Lloop8

    # combine the two vector accumulators
    vaddpd      %ymm1, %ymm0, %ymm0

.Ltail:
    # remaining elements: n & 7
    and         $7, %rdi
    je          .Lreduce

.Ltailloop:
    vmovsd      (%rsi), %xmm2
    vmulsd      %xmm2, %xmm2, %xmm2
    vaddsd      %xmm2, %xmm0, %xmm0         # add into lane 0 of ymm0
    add         $8, %rsi
    sub         $1, %rdi
    jnz         .Ltailloop

.Lreduce:
    # ymm0 holds 4 partial sums s0..s3 (unused lanes are zero).
    # vhaddpd per 128-bit lane: low lane  -> [s0+s1, s2+s3], high lane -> [s2+s3, s2+s3]
    vhaddpd     %ymm0, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1            # xmm1 = [s2+s3, ...]
    vaddsd      %xmm1, %xmm0, %xmm0          # s0+s1 + s2+s3
    vsqrtsd     %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
