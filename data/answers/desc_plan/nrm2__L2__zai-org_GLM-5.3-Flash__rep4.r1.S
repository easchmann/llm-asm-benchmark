# double nrm2(long n, const double *x)
# Returns ||x||_2 = sqrt(sum of x[i]^2), n >= 1.
# GNU assembler, AT&T syntax, x86-64 System V Linux.
# Uses AVX (no AVX-512, no FMA3 assumption).
#
# Register assignment:
#   rdi = n (unchanged; tail-loop bound)
#   rsi = base pointer x (never modified)
#   rdx = n & ~7 (vector-loop element limit)
#   rax = element index i; addresses are (%rsi,%rax,8)
#   ymm0 = accumulator A0 (doubles 0..3 of each 8-element iteration)
#   ymm1 = accumulator A1 (doubles 4..7) - second chain to hide vaddpd latency
#   ymm2, ymm3 : loads, squared in place
#   xmm4 = scalar tail accumulator
#
# IMPORTANT: the tail accumulator must NOT live in xmm2/xmm3, because those
# alias the low halves of the ymm2/ymm3 load registers used by the vector
# loop. xmm4 is safe since ymm4 is never used.

    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    # rdx = n & ~7 (largest multiple of 8 <= n, limit of the vector loop)
    mov     %rdi, %rdx
    and     $-8, %rdx

    # Zero accumulators
    vxorpd  %xmm0, %xmm0, %xmm0        # zeroes all of ymm0
    vxorpd  %xmm1, %xmm1, %xmm1        # zeroes all of ymm1
    vxorpd  %xmm4, %xmm4, %xmm4        # scalar tail accumulator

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
    # rax == rdx here; loop while rax < n.
    cmp     %rdi, %rax
    jae     .Lred
.Ltail_loop:
    vmovsd  (%rsi,%rax,8), %xmm3       # x[i]  (ymm3 is dead by now)
    vmulsd  %xmm3, %xmm3, %xmm3        # square
    vaddsd  %xmm3, %xmm4, %xmm4        # accumulate
    add     $1, %rax
    cmp     %rdi, %rax
    jb      .Ltail_loop

.Lred:
    # Horizontal reduction of the two 4-lane accumulators + tail scalar sum.
    vaddpd        %ymm1, %ymm0, %ymm0  # combine A0 and A1: {a0,a1,a2,a3}
    vextractf128  $1, %ymm0, %xmm1     # xmm1 = {a2, a3}
    vaddpd        %xmm1, %xmm0, %xmm0  # xmm0 = {a0+a2, a1+a3}
    vpermilpd     $1, %xmm0, %xmm1     # xmm1 = {a1+a3, a0+a2}
    vaddsd        %xmm1, %xmm0, %xmm0  # low lane = full 4-lane sum
    vaddsd        %xmm4, %xmm0, %xmm0  # add scalar tail sum
    vsqrtsd       %xmm0, %xmm0, %xmm0  # sqrt of the total sum of squares

    vzeroupper                         # clear upper YMM halves
    ret
    .size   nrm2, .-nrm2
