# double nrm2(long n, const double *x)
# Returns ||x||_2 = sqrt(sum of x[i]^2), n >= 1.
# GNU assembler, AT&T syntax, x86-64 System V Linux.
# Uses AVX (no AVX-512, no FMA3 assumption).

    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    # Inputs: rdi = n, rsi = x
    # Registers used: rax = element index, rdx = vector-loop limit (n & ~7),
    # rdi = n (tail-loop bound), rsi = base pointer (never modified).
    # ymm0, ymm1 : two vector accumulators; xmm2 : scalar tail accumulator.
    # xmm2/ymm3 : loads. None of these are callee-saved, so no stack frame.

    # rdx = n & ~7   (largest multiple of 8 <= n, limit of the vector loop)
    mov     %rdi, %rdx
    and     $-8, %rdx

    # Zero accumulators
    vxorpd  %xmm0, %xmm0, %xmm0        # zeroes all of ymm0
    vxorpd  %xmm1, %xmm1, %xmm1        # zeroes all of ymm1
    vxorpd  %xmm2, %xmm2, %xmm2        # scalar tail accumulator

    xor     %eax, %eax                 # index i = 0

    # Skip the vector loop entirely if there are fewer than 8 elements
    cmp     %rdx, %rax
    jae     .Ltail

.Lvec:
    # Block 1: x[i .. i+3]
    vmovupd (%rsi,%rax,8), %ymm2       # byte offset = 8*i
    vmulpd  %ymm2, %ymm2, %ymm2        # square
    vaddpd  %ymm2, %ymm0, %ymm0        # accumulate into A0

    # Block 2: x[i+4 .. i+7]
    vmovupd 32(%rsi,%rax,8), %ymm3
    vmulpd  %ymm3, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1        # accumulate into A1

    add     $8, %rax                   # two 4-element blocks per iteration
    cmp     %rdx, %rax
    jb      .Lvec

.Ltail:
    # Process remaining n mod 8 elements one at a time (0..7 of them).
    # Loop while rax < n.
    cmp     %rdi, %rax
    jae     .Lred
.Ltail_loop:
    vmovsd  (%rsi,%rax,8), %xmm3       # x[i]
    vmulsd  %xmm3, %xmm3, %xmm3        # square
    vaddsd  %xmm3, %xmm2, %xmm2        # accumulate
    add     $1, %rax
    cmp     %rdi, %rax
    jb      .Ltail_loop

.Lred:
    # Horizontal reduction of the two 4-lane accumulators + tail scalar sum.
    # A correction to the original plan: after vhaddpd (or equivalently the
    # permil+vaddsd pair below) the low lane is already the full 4-lane sum;
    # adding it again would double the result. Use permil+vaddsd only.
    vaddpd        %ymm1, %ymm0, %ymm0  # combine A0 and A1: {x0,x1,x2,x3}
    vextractf128  $1, %ymm0, %xmm1     # xmm1 = {x2, x3}
    vaddpd        %xmm1, %xmm0, %xmm0  # xmm0 = {x0+x2, x1+x3}
    vpermilpd     $1, %xmm0, %xmm1     # xmm1 = {x1+x3, ...}
    vaddsd        %xmm1, %xmm0, %xmm0  # full 4-lane sum in low lane
    vaddsd        %xmm2, %xmm0, %xmm0  # add scalar tail sum
    vsqrtsd       %xmm0, %xmm0, %xmm0  # sqrt of the total

    vzeroupper                         # hygiene: clear upper YMM halves
    ret
    .size   nrm2, .-nrm2
