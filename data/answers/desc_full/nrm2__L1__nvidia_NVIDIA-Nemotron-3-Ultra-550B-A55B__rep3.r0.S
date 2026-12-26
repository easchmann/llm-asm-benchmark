.section .text
.globl nrm2
.type nrm2, @function
nrm2:
    # rdi = n (long)
    # rsi = x (const double *)
    # Return value in xmm0

    testq   %rdi, %rdi
    jle     .Lreturn_zero

    # Vector accumulator (ymm0) and scalar remainder accumulator (xmm1)
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %xmm1, %xmm1, %xmm1

    # Main vector loop: process 4 doubles per iteration (AVX2 256-bit)
    movq    %rdi, %rax
    shrq    $2, %rax            # rax = n / 4
    testq   %rax, %rax
    jz      .Lremainder

.Lvector_loop:
    vmovupd (%rsi), %ymm2       # Load 4 doubles (unaligned)
    vmulpd  %ymm2, %ymm2, %ymm2 # Square
    vaddpd  %ymm2, %ymm0, %ymm0 # Accumulate
    addq    $32, %rsi           # Advance pointer by 4*8 bytes
    decq    %rax
    jnz     .Lvector_loop

.Lremainder:
    # Handle remaining 0-3 elements (n % 4)
    andq    $3, %rdi            # rdi = n % 4
    testq   %rdi, %rdi
    jz      .Lhsum

.Lscalar_loop:
    vmovsd  (%rsi), %xmm2       # Load 1 double
    vmulsd  %xmm2, %xmm2, %xmm2 # Square
    vaddsd  %xmm2, %xmm1, %xmm1 # Accumulate scalar
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lscalar_loop

.Lhsum:
    # Horizontal sum of ymm0 (vector accumulator) into xmm0
    # ymm0 = [q3, q2 | q1, q0] (high 128 | low 128)
    vextractf128 $1, %ymm0, %xmm2   # xmm2 = [q3, q2]
    vaddpd       %xmm2, %xmm0, %xmm0 # xmm0 = [q1+q3, q0+q2]
    vhaddpd      %xmm0, %xmm0, %xmm0 # xmm0[63:0] = (q0+q2)+(q1+q3) = total sum

    # Add scalar remainder sum
    vaddsd  %xmm1, %xmm0, %xmm0

    # Square root
    vsqrtsd %xmm0, %xmm0, %xmm0

    # Clean upper YMM state (good practice for leaf functions using AVX)
    vzeroupper
    ret

.Lreturn_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
