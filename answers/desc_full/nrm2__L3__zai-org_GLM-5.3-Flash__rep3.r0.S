# double nrm2(long n, const double *x)
# Returns sqrt(sum of x[i]^2).
# Uses AVX (ymm) for the bulk loop, scalar double for the remainder.
# No AVX-512, no external calls, System V AMD64 ABI.

    .text
    .globl  nrm2
    .type   nrm2, @function

# Registers:
#   %rdi = n
#   %rsi = x
#   %xmm0 / %ymm0 = accumulator
#   %rcx = remainder count (n & 3)
#   %rdx = block count (n >> 2)
#   %xmm1 / %ymm1 = temporaries

nrm2:
    vpxor       %ymm0, %ymm0, %ymm0          # ymm0 (incl. xmm0) = 0

    # ---- scalar remainder: handle n % 4 elements first ----
    mov         %rdi, %rcx
    and         $3,   %ecx
    jz          .Lblocks
.Lrem_loop:
    movsd       (%rsi), %xmm2
    mulsd       %xmm2, %xmm2                 # x[i]^2
    addsd       %xmm2, %xmm0                 # accumulate scalar sum
    add         $8,    %rsi
    dec         %rcx
    jnz         .Lrem_loop

    # ---- vector loop: 4 doubles per iteration ----
.Lblocks:
    mov         %rdi, %rdx
    shr         $2,   %rdx
    jz          .Ldone
.Lblk_loop:
    vmovupd     (%rsi), %ymm1
    vmulpd      %ymm1, %ymm1, %ymm1          # squares of 4 elements
    vaddpd      %ymm1, %ymm0, %ymm0          # accumulate into ymm0
    add         $32,   %rsi
    dec         %rdx
    jnz         .Lblk_loop

    # ---- horizontal reduction of the 4 lanes ----
.Ldone:
    vextractf128 $1, %ymm0, %xmm1             # xmm1 = lanes [2,3]
    vaddpd      %xmm1, %xmm0, %xmm0           # low lane  = lane0+lane2, high = lane1+lane3
    vunpckhpd   %xmm0, %xmm0, %xmm1           # xmm1 = high 64 bits (lane1+lane3)
    vaddsd      %xmm1, %xmm0, %xmm0           # scalar sum including remainder part
    vsqrtsd     %xmm0, %xmm0, %xmm0           # sqrt
    vzeroupper
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
