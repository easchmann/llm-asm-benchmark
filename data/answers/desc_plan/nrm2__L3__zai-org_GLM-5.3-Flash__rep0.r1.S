# double nrm2(long n, const double *x)
# GNU assembler, AT&T syntax, x86-64 System V
# Uses AVX (256-bit) for the main loop, SSE2/AVX scalar for the tail.
# No AVX-512, no external calls, no stack frame needed.

    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    # rdi = n, rsi = x
    mov     %rdi, %rdx          # rdx <- n (copy for remainder)
    shr     $2, %rdi            # rdi <- floor(n/4): number of 4-double blocks
    and     $3, %rdx            # rdx <- n & 3: remainder count (0..3)

    vpxor   %xmm0, %xmm0, %xmm0 # ymm0 = accumulator #1 = 0
    vpxor   %xmm1, %xmm1, %xmm1 # ymm1 = accumulator #2 = 0

    cmp     $2, %rdi
    jb      .Ltail              # fewer than 2 blocks -> go straight to tail

.Lodd:
    test    $1, %rdi
    jz      .Leven              # even block count -> straight to 2-way loop
    # handle one block so the main loop runs in pairs
    vmovupd (%rsi), %ymm2       # load 4 doubles (unaligned is fine)
    vmulpd  %ymm2, %ymm2, %ymm2 # square all 4 lanes
    vaddpd  %ymm2, %ymm0, %ymm0 # accumulate
    add     $32, %rsi
    dec     %rdi
    jz      .Ltail

.Leven:
.Lvec:
    vmovupd   (%rsi), %ymm2
    vmulpd    %ymm2, %ymm2, %ymm2
    vaddpd    %ymm2, %ymm0, %ymm0
    vmovupd   32(%rsi), %ymm3
    vmulpd    %ymm3, %ymm3, %ymm3
    vaddpd    %ymm3, %ymm1, %ymm1
    add       $64, %rsi
    sub       $2, %rdi
    ja        .Lvec

.Ltail:
    test    %rdx, %rdx
    jz      .Lreduce
.Ltail_loop:
    movsd   (%rsi), %xmm2       # scalar load: never reads past the array
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0        # add x[i]^2 into the running sum
    add     $8, %rsi
    dec     %rdx
    jnz     .Ltail_loop

.Lreduce:
    # combine the two 4-lane accumulators
    vaddpd        %ymm1, %ymm0, %ymm0   # ymm0 = {s0, s1, s2, s3} sums of squares
    vextractf128  $1, %ymm0, %xmm1      # xmm1 = {s2, s3}
    vaddpd        %xmm1, %xmm0, %xmm0   # xmm0 = {s0+s2, s1+s3}
    vmovhlps      %xmm0, %xmm0, %xmm1   # xmm1 lane0 = s1+s3
    vaddsd        %xmm1, %xmm0, %xmm0   # xmm0 lane0 = total sum of squares
    vsqrtsd       %xmm0, %xmm0, %xmm0   # sqrt of the total
    vzeroupper
    ret
