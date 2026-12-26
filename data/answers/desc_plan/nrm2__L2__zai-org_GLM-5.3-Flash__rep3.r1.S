# double nrm2(long n, const double *x)
# GNU assembler, AT&T syntax, x86-64 System V
# SSE2-only implementation (baseline on x86-64). Result in xmm0 low double.

    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    endbr64
    # rdi = n, rsi = x
    # xmm1: vector accumulator pair 1, xmm2: vector accumulator pair 2
    xorpd   %xmm1, %xmm1
    xorpd   %xmm2, %xmm2

    # rax = number of full 4-element blocks = n >> 2
    # rcx = leftover elements = n & 3
    mov     %rdi, %rax
    shr     $2, %rax
    mov     %rdi, %rcx
    and     $3, %rcx

    # ---- main vector loop: 4 doubles per iteration (two XMM pairs) ----
.Lmain:
    movupd  (%rsi), %xmm0          # load x[i], x[i+1]
    mulpd   %xmm0, %xmm0           # square
    addpd   %xmm0, %xmm1           # accumulate
    movupd  16(%rsi), %xmm0        # load x[i+2], x[i+3]
    mulpd   %xmm0, %xmm0           # square
    addpd   %xmm0, %xmm2           # accumulate (second accumulator for ILP)
    add     $32, %rsi              # advance pointer (4 * 8 bytes)
    dec     %rax
    jnz     .Lmain

    # merge second accumulator
    addpd   %xmm2, %xmm1

    # ---- scalar tail loop: 0..3 leftover doubles ----
    # Guard: the loop below is a loop-until-zero; must not run when rcx == 0.
    test    %rcx, %rcx
    jz      .Lreduce
.Ltail:
    movsd   (%rsi), %xmm0          # load one double
    mulsd   %xmm0, %xmm0           # square it
    addsd   %xmm0, %xmm1           # accumulate into low lane
    add     $8, %rsi
    dec     %rcx
    jnz     .Ltail

.Lreduce:
    # ---- horizontal reduction of xmm1 = [lo_sum(+tail), hi_sum] ----
    movapd  %xmm1, %xmm0
    unpckhpd %xmm1, %xmm0          # xmm0 = [hi, hi]
    addsd   %xmm1, %xmm0           # xmm0 low lane = lo_sum + hi_sum
    sqrtsd  %xmm0, %xmm0           # sqrt of the sum of squares
    ret
    .size   nrm2, .-nrm2
