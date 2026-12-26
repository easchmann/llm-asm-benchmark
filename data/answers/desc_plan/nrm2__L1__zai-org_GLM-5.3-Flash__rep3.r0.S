# nrm2 - compute sqrt(sum of squares) of a double array
# double nrm2(long n, const double *x)
# GNU assembler, AT&T syntax, System V x86-64 Linux
# Uses AVX (256-bit) for the main loop, AVX-encoded scalar ops for the tail.

    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # RDI = n, RSI = x
    vxorpd  %xmm0, %xmm0, %xmm0          # accumulator = 0 (zeroes YMM0 too)

    movq    %rdi, %rax                   # RAX = n
    andq    $3, %rax                     # RAX = tail = n & 3
    shrq    $2, %rdi                     # RDI = number of 4-element blocks
    movq    %rdi, %rcx                   # RCX = block counter

    # ---- main vector loop: process 4 doubles per iteration ----
    testq   %rcx, %rcx
    jz      .Ltail
.Lvec:
    vmovupd (%rsi), %ymm1                # load 4 unaligned doubles
    addq    $32, %rsi                    # advance pointer
    vmulpd  %ymm1, %ymm1, %ymm1          # square
    vaddpd  %ymm1, %ymm0, %ymm0          # accumulate
    decq    %rcx
    jnz     .Lvec

.Ltail:
    # ---- tail loop: process remaining (n & 3) doubles scalar ----
    testq   %rax, %rax
    jz      .Lreduce
.Ltailloop:
    vmovsd  (%rsi), %xmm1                # load one double
    addq    $8, %rsi
    vmulsd  %xmm1, %xmm1, %xmm1          # square
    vaddsd  %xmm1, %xmm0, %xmm0          # accumulate
    decq    %rax
    jnz     .Ltailloop

.Lreduce:
    # ---- horizontal reduction of the 4-lane accumulator ----
    vextractf128 $1, %ymm0, %xmm1        # upper 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0          # combine two halves
    vunpckhpd %xmm0, %xmm0, %xmm1        # get lane 1 of the low pair
    vaddsd  %xmm1, %xmm0, %xmm0          # total sum in low double

    vsqrtsd %xmm0, %xmm0, %xmm0          # sqrt of the sum of squares
    ret

    .size nrm2, .-nrm2
