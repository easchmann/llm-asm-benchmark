.text
.globl scal
.type scal, @function
.align 16

scal:
    # void scal(long n, double a, double *x)
    # Arguments: n in %rdi, a in %xmm0, x in %rsi
    testq   %rdi, %rdi
    jle     .Lend

    # Broadcast scalar a to all 4 lanes of YMM0
    vbroadcastsd  %xmm0, %ymm0

    # Compute vector loop count (n / 4)
    movq    %rdi, %rcx
    shrq    $2, %rcx          # %rcx = n / 4
    jz      .Lremainder       # If n < 4, skip vector loop

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi), %ymm1          # Load 4 doubles (unaligned)
    vmulpd  %ymm0, %ymm1, %ymm1    # Multiply by a
    vmovupd %ymm1, (%rsi)          # Store back
    addq    $32, %rsi              # Advance pointer by 4 doubles
    decq    %rcx
    jnz     .Lvector_loop

.Lremainder:
    # Handle remaining 0-3 elements
    andq    $3, %rdi
    jz      .Lend

    .p2align 4
.Lscalar_loop:
    vmovsd  (%rsi), %xmm1          # Load one double
    vmulsd  %xmm0, %xmm1, %xmm1    # Multiply by a (original a in %xmm0)
    vmovsd  %xmm1, (%rsi)          # Store back
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lscalar_loop

.Lend:
    vzeroupper          # Avoid AVX-SSE transition penalty
    ret

.size scal, .-scal
