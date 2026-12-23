# double nrm2(long n, const double *x)
# System V AMD64, GNU as, AT&T syntax.
# n in %rdi, x in %rsi, result (double) in %xmm0.

    .text
    .globl nrm2
    .type   nrm2, @function
nrm2:
    # Zero accumulators (YMM0, YMM1)
    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1

    # Vector element count: %rcx = n & ~3  (floor(n/4)*4)
    movq    %rdi, %rcx
    andq    $-4, %rcx

    # ---- Phase A: AVX vector loop, 4 doubles per iteration ----
    xorq    %rax, %rax                  # element index
.Lvec_loop:
    cmpq    %rcx, %rax
    jae     .Lfold
    vmovupd (%rsi,%rax,8), %ymm2       # load 4 doubles (unaligned is fine)
    vmovupd 32(%rsi,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm2, %ymm2        # square
    vmulpd  %ymm3, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0        # accumulate (two accumulators for ILP)
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $4, %rax
    jmp     .Lvec_loop

    # ---- Fold 256-bit accumulators down to a scalar in xmm0 ----
.Lfold:
    vextractf128 $1, %ymm0, %xmm2      # high lane of acc0
    vextractf128 $1, %ymm1, %xmm3      # high lane of acc1
    vaddpd  %xmm2, %xmm0, %xmm0        # acc0 = lo + hi (each 2-lane)
    vaddpd  %xmm3, %xmm1, %xmm1        # acc1 = lo + hi
    vaddpd  %xmm1, %xmm0, %xmm0        # add the two partial sums
    haddpd  %xmm0, %xmm0               # horizontal add: low lane = total

    # ---- Phase B: scalar remainder loop (0..3 elements) ----
    movq    %rcx, %rax                 # continue from where vectors stopped
.Ltail_loop:
    cmpq    %rdi, %rax                 # while (i < n)
    jae     .Ldone
    movsd   (%rsi,%rax,8), %xmm1
    mulsd   %xmm1, %xmm1               # square
    addsd   %xmm1, %xmm0               # accumulate
    incq    %rax
    jmp     .Ltail_loop

.Ldone:
    sqrtsd  %xmm0, %xmm0               # sqrt of the sum (low double)
    vzeroupper                         # clear upper YMM state before returning
    ret

    .size   nrm2, .-nrm2
