# nrm2 - compute sqrt(sum of squares) of a double array
# double nrm2(long n, const double *x)
# GNU assembler, AT&T syntax, System V x86-64 Linux
# AVX (256-bit) main loop; AVX-encoded scalar ops for the tail.
#
# NOTE: the scalar tail accumulator is kept in XMM2, NOT in XMM0.
# VEX.128 instructions (vaddsd, vmulsd, ...) zero bits 255:128 of their
# YMM destination, so accumulating the tail into XMM0 would destroy
# lanes 2 and 3 of the YMM0 vector accumulator.

    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # RDI = n, RSI = x
    vxorpd  %xmm0, %xmm0, %xmm0          # 4-lane vector accumulator = 0 (zeroes YMM0)
    vxorpd  %xmm2, %xmm2, %xmm2          # separate scalar accumulator for the tail

    movq    %rdi, %rax                   # RAX = n
    andq    $3, %rax                     # RAX = tail = n & 3
    shrq    $2, %rdi                     # RDI = number of 4-element blocks
    movq    %rdi, %rcx                   # RCX = block counter

    # ---- main vector loop: process 4 doubles per iteration ----
    testq   %rcx, %rcx
    jz      .Ltail
.Lvec:
    vmovupd (%rsi), %ymm1                # load 4 unaligned doubles
    addq    $32, %rsi                    # advance pointer by 4 * 8 bytes
    vmulpd  %ymm1, %ymm1, %ymm1          # square
    vaddpd  %ymm1, %ymm0, %ymm0          # accumulate into all 4 lanes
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
    vaddsd  %xmm1, %xmm2, %xmm2          # accumulate into the SEPARATE scalar acc
    decq    %rax
    jnz     .Ltailloop

.Lreduce:
    # ---- horizontal reduction of the 4-lane vector accumulator ----
    # All needed lanes are extracted first, so VEX.128 zeroing of upper
    # bits cannot lose data.
    vextractf128 $1, %ymm0, %xmm1        # xmm1 = lanes 2,3
    vaddpd  %xmm1, %xmm0, %xmm0          # xmm0 = [l0+l2, l1+l3]
    vunpckhpd %xmm0, %xmm0, %xmm1        # xmm1 = lane 1 of the low pair
    vaddsd  %xmm1, %xmm0, %xmm0          # low double = l0+l1+l2+l3
    vaddsd  %xmm2, %xmm0, %xmm0          # add the scalar tail sum

    vsqrtsd %xmm0, %xmm0, %xmm0          # sqrt of the sum of squares
    vzeroupper                           # clean YMM state for SSE code in caller
    ret

    .size nrm2, .-nrm2
