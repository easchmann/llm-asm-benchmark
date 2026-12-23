.section .text
.globl dot
.type dot, @function

dot:
    # Arguments:
    #   RDI = n (long)
    #   RSI = x (const double *)
    #   RDX = y (const double *)
    # Return: XMM0 = double result

    # Zero vector accumulator (YMM0) and scalar remainder accumulator (XMM1)
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %xmm1, %xmm1, %xmm1

    # ---- Vector loop (4 doubles per iteration, AVX2 256-bit) ----
    movq    %rdi, %rcx          # RCX = n
    shrq    $2, %rcx            # RCX = n / 4
    testq   %rcx, %rcx
    jz      .Lremainder         # Skip vector loop if n < 4

.Lvector_loop:
    vmovupd (%rsi), %ymm1       # Load 4 doubles from x
    vmovupd (%rdx), %ymm2       # Load 4 doubles from y
    vmulpd  %ymm2, %ymm1, %ymm1 # Multiply element-wise
    vaddpd  %ymm1, %ymm0, %ymm0 # Accumulate
    addq    $32, %rsi           # Advance x pointer by 4*8 bytes
    addq    $32, %rdx           # Advance y pointer by 4*8 bytes
    decq    %rcx
    jnz     .Lvector_loop

    # ---- Remainder loop (0-3 elements, scalar) ----
.Lremainder:
    movq    %rdi, %rcx          # RCX = n
    andq    $3, %rcx            # RCX = n % 4
    testq   %rcx, %rcx
    jz      .Lreduce            # Skip if no remainder

.Lremainder_loop:
    vmovsd  (%rsi), %xmm2       # Load one double from x
    vmovsd  (%rdx), %xmm3       # Load one double from y
    vmulsd  %xmm3, %xmm2, %xmm2 # Multiply
    vaddsd  %xmm2, %xmm1, %xmm1 # Accumulate in scalar register
    addq    $8, %rsi            # Advance x pointer by 8 bytes
    addq    $8, %rdx            # Advance y pointer by 8 bytes
    decq    %rcx
    jnz     .Lremainder_loop

    # ---- Horizontal reduction of vector accumulator (YMM0 -> XMM0) ----
.Lreduce:
    vextractf128 $1, %ymm0, %xmm2   # High 128 bits to XMM2
    vaddpd       %xmm2, %xmm0, %xmm0 # Add high to low (two partial sums in XMM0)
    vmovhlps     %xmm0, %xmm2        # Move high 64 bits of XMM0 to low 64 bits of XMM2
    vaddsd       %xmm2, %xmm0, %xmm0 # Final sum in low 64 bits of XMM0

    # ---- Add scalar remainder ----
    vaddsd       %xmm1, %xmm0, %xmm0 # XMM0 = vector_sum + scalar_sum

    ret
.size dot, .-dot
