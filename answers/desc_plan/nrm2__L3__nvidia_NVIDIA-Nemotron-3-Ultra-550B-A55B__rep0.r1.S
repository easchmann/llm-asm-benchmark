.globl nrm2
.type nrm2, @function
nrm2:
    # RDI = n (long), RSI = x (const double*)
    # Return value in XMM0

    # Vector loop count = n / 4
    mov     %rdi, %rcx
    shr     $2, %rcx

    # Remainder count = n % 4
    mov     %rdi, %rdx
    and     $3, %rdx

    # Zero accumulator YMM0
    vxorpd  %ymm0, %ymm0, %ymm0

    # Vector loop: process 4 doubles per iteration
    test    %rcx, %rcx
    jz      .Lremainder

.Lvector_loop:
    vmovupd (%rsi), %ymm1          # Load 4 doubles (unaligned)
    vmulpd  %ymm1, %ymm1, %ymm1    # Square each element
    vaddpd  %ymm1, %ymm0, %ymm0    # Accumulate
    addq    $32, %rsi              # Advance pointer by 4*8 bytes
    decq    %rcx
    jnz     .Lvector_loop

# Remainder loop: process 1-3 elements
.Lremainder:
    test    %rdx, %rdx
    jz      .Lreduce

.Lscalar_loop:
    movsd   (%rsi), %xmm1          # Load one double
    mulsd   %xmm1, %xmm1           # Square
    addsd   %xmm1, %xmm0           # Accumulate into low element of YMM0
    addq    $8, %rsi               # Advance pointer by 8 bytes
    decq    %rdx
    jnz     .Lscalar_loop

# Horizontal reduction of YMM0 to scalar in XMM0
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1  # High 128 bits -> XMM1
    vaddpd  %xmm1, %xmm0, %xmm0    # Add low and high halves (2 doubles each)
    vpermilpd $1, %xmm0, %xmm1     # Swap the two doubles in XMM0 (imm8=1)
    vaddsd  %xmm1, %xmm0, %xmm0    # Sum the two doubles -> total sum in XMM0[63:0]

# Square root
    vsqrtsd %xmm0, %xmm0, %xmm0    # sqrt(sum)

    ret

.size nrm2, .-nrm2
