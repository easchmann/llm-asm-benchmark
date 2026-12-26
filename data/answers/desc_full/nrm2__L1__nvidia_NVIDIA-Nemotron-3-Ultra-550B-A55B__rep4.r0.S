.section .text
.global nrm2
.type nrm2, @function
nrm2:
    # rdi = n (long)
    # rsi = x (const double *)
    # Return: xmm0 = double (sqrt of sum of squares)

    vxorpd  %ymm0, %ymm0, %ymm0          # Zero vector accumulator (sum of squares)
    cmpq    $4, %rdi
    jl      .Lscalar_start               # If n < 4, skip vector loop

.Lvector_loop:
    vmovupd (%rsi), %ymm1                # Load 4 doubles (unaligned)
    vmulpd  %ymm1, %ymm1, %ymm1          # Square elements
    vaddpd  %ymm1, %ymm0, %ymm0          # Accumulate
    addq    $32, %rsi                    # Advance pointer by 4 * 8 bytes
    subq    $4, %rdi                     # Decrement count by 4
    cmpq    $4, %rdi
    jge     .Lvector_loop

# Horizontal reduction of ymm0 (4 doubles) to xmm0 (scalar)
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1        # Extract high 128 bits (elements 2,3)
    vaddpd  %xmm1, %xmm0, %xmm0          # Add to low 128 bits (elements 0,1) -> xmm0 = [sum23, sum01]
    vhaddpd %xmm0, %xmm0, %xmm0          # Horizontal add -> xmm0 = [sum01+sum23, sum01+sum23]

.Lscalar_start:
    testq   %rdi, %rdi
    jz      .Lsqrt

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1                # Load 1 double
    vmulsd  %xmm1, %xmm1, %xmm1          # Square
    vaddsd  %xmm1, %xmm0, %xmm0          # Accumulate scalar
    addq    $8, %rsi                     # Advance pointer
    decq    %rdi
    jnz     .Lscalar_loop

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0          # Square root
    ret

.size nrm2, .-nrm2
