.code64

.section .text
.globl dot
.type dot, @function
dot:
    # Input:  %rdi = n (long), %rsi = x (const double*), %rdx = y (const double*)
    # Return: %xmm0 = dot product (double)

    # Compute vector count (n/4) and scalar remainder (n%4)
    movq    %rdi, %rax            # %rax = n
    movq    %rax, %rcx
    shrq    $2, %rcx              # %rcx = n / 4 (number of YMM vectors)
    andq    $3, %rax              # %rax = n % 4 (scalar remainder)
    movq    %rax, %r8             # %r8 = scalar remainder (save for tail)

    # Split vector count into main loop iterations (4 vectors/iter) and vector remainder
    movq    %rcx, %rax            # %rax = vector count
    shrq    $2, %rax              # %rax = main loop iteration count (each does 4 vectors = 16 doubles)
    andq    $3, %rcx              # %rcx = vector remainder (0..3 vectors)

    # Zero four accumulators for ILP
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    testq   %rax, %rax
    jz      .Lvector_remainder

.Lvector_loop:
    # Load 4 vectors (16 doubles) from x
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7

    # Multiply with corresponding y vectors (memory operand must be first in AT&T syntax)
    vmulpd  (%rdx), %ymm4, %ymm4
    vmulpd  32(%rdx), %ymm5, %ymm5
    vmulpd  64(%rdx), %ymm6, %ymm6
    vmulpd  96(%rdx), %ymm7, %ymm7

    # Accumulate into 4 independent sums
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    # Advance pointers by 128 bytes (16 doubles)
    addq    $128, %rsi
    addq    $128, %rdx

    decq    %rax
    jnz     .Lvector_loop

.Lvector_remainder:
    # Handle 0..3 remaining full vectors (each 4 doubles)
    testq   %rcx, %rcx
    jz      .Lhorizontal_reduce

    vxorpd  %ymm4, %ymm4, %ymm4    # single accumulator for remainder

.Lvec_rem_loop:
    vmovupd (%rsi), %ymm5
    vmulpd  (%rdx), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lvec_rem_loop

    vaddpd  %ymm4, %ymm0, %ymm0    # merge remainder into main accumulator

.Lhorizontal_reduce:
    # Combine four YMM accumulators into %ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # Reduce %ymm0 (4 doubles) to scalar in %xmm0
    vextractf128 $1, %ymm0, %xmm1  # high 128 bits
    vaddpd       %xmm1, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0
    # Result now in low 64 bits of %xmm0

.Lscalar_loop:
    # Handle 0..3 remaining scalar elements
    testq   %r8, %r8
    jz      .Ldone

    movq    %r8, %rcx
.Lscalar_iter:
    movsd   (%rsi), %xmm1
    mulsd   (%rdx), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_iter

.Ldone:
    vzeroupper
    ret

.size dot, .-dot
