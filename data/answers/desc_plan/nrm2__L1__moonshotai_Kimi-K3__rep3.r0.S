    .text
    .globl  nrm2
    .type   nrm2, @function

# double nrm2(long n, const double *x)
#   rdi = n (>= 1), rsi = x
#   returns sqrt(sum_i x[i]^2) in xmm0
# Leaf function: touches no stack, uses only caller-saved registers.

nrm2:
    # --- Step 0: zero accumulators, derive loop counts ---
    vxorpd  %ymm0, %ymm0, %ymm0       # ymm0 = 4-lane vector accumulator = 0
    vxorpd  %xmm2, %xmm2, %xmm2       # xmm2 = scalar tail accumulator  = 0

    movq    %rdi, %rcx
    shrq    $2, %rcx                  # rcx = q = n >> 2  (vector iterations)
    movq    %rdi, %rdx
    andq    $3, %rdx                  # rdx = r = n & 3   (scalar tail count)

    # --- Step 1: vector loop, q iterations, 4 doubles (32 bytes) each ---
    testq   %rcx, %rcx
    jz      .Ltail                    # skip when n < 4
.Lvec_loop:
    vmovupd (%rsi), %ymm1             # load elements 4k..4k+3
    vmulpd  %ymm1, %ymm1, %ymm1       # square each lane
    vaddpd  %ymm1, %ymm0, %ymm0       # accumulate
    addq    $32, %rsi
    decq    %rcx
    jnz     .Lvec_loop

    # --- Step 2: scalar tail loop, r iterations, 1 double each ---
.Ltail:
    testq   %rdx, %rdx
    jz      .Lreduce                  # skip when n % 4 == 0
.Ltail_loop:
    vmovsd  (%rsi), %xmm1             # load one element
    vmulsd  %xmm1, %xmm1, %xmm1       # square
    vaddsd  %xmm1, %xmm2, %xmm2       # accumulate
    addq    $8, %rsi
    decq    %rdx
    jnz     .Ltail_loop

    # --- Step 3: horizontal reduction of ymm0 ---
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1     # xmm1 = high 128 bits of ymm0
    vaddpd  %xmm1, %xmm0, %xmm0       # two partial sums in lanes 0,1
    vunpckhpd %xmm0, %xmm0, %xmm1     # xmm1[0] = xmm0[1]
    vaddsd  %xmm1, %xmm0, %xmm0       # full vector sum in xmm0[0]
    vaddsd  %xmm2, %xmm0, %xmm0       # fold in scalar tail sum

    # --- Step 4: square root ---
    vsqrtsd %xmm0, %xmm0, %xmm0

    # --- Step 5: clean AVX state and return ---
    vzeroupper
    ret

    .size   nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
