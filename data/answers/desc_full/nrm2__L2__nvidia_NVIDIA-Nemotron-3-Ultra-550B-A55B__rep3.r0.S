.section .text
.globl nrm2
.type nrm2, @function
nrm2:
.cfi_startproc
    # RDI = n (long), RSI = x (const double*)
    # Return value in XMM0

    vxorpd   %ymm0, %ymm0, %ymm0          # Clear AVX accumulator (sum of squares)

    movq     %rdi, %rcx                   # RCX = n
    shrq     $2, %rcx                     # RCX = n / 4 (vector loop count)
    jz       .Lscalar                     # If n < 4, skip vector loop

    .p2align 4
.Lvector:
    vmovupd  (%rsi), %ymm1                # Load 4 doubles (unaligned)
    vmulpd   %ymm1, %ymm1, %ymm1          # Square elements
    vaddpd   %ymm1, %ymm0, %ymm0          # Accumulate
    addq     $32, %rsi                    # Advance pointer by 4*8 bytes
    decq     %rcx
    jnz      .Lvector

.Lscalar:
    movq     %rdi, %rcx                   # RCX = n
    andq     $3, %rcx                     # RCX = n % 4 (remainder count)
    jz       .Lhsum                       # No remainder

    cmpq     $3, %rcx
    je       .Lrem3
    cmpq     $2, %rcx
    je       .Lrem2

    # Remainder 1
    vmovsd   (%rsi), %xmm1
    vmulsd   %xmm1, %xmm1, %xmm1
    vaddsd   %xmm1, %xmm0, %xmm0          # Add to low qword of YMM0
    jmp      .Lhsum

.Lrem2:
    vmovupd  (%rsi), %xmm1                # Load 2 doubles
    vmulpd   %xmm1, %xmm1, %xmm1
    vaddpd   %xmm1, %xmm0, %xmm0
    jmp      .Lhsum

.Lrem3:
    vmovupd  (%rsi), %xmm1                # Load first 2 doubles
    vmulpd   %xmm1, %xmm1, %xmm1
    vaddpd   %xmm1, %xmm0, %xmm0
    vmovsd   16(%rsi), %xmm1              # Load 3rd double
    vmulsd   %xmm1, %xmm1, %xmm1
    vaddsd   %xmm1, %xmm0, %xmm0

.Lhsum:
    # Horizontal sum of YMM0 (4 partial sums) -> XMM0 low qword
    vextractf128 $1, %ymm0, %xmm1         # Extract high 128 bits (elements 2,3)
    vaddpd   %xmm1, %xmm0, %xmm0          # Add high to low (elements 0,1) -> 2 sums in XMM0
    vhaddpd  %xmm0, %xmm0, %xmm0          # Horizontal add: xmm0[63:0] += xmm0[127:64]

    vsqrtsd  %xmm0, %xmm0, %xmm0          # Square root of sum
    ret
.cfi_endproc
.size nrm2, .-nrm2
