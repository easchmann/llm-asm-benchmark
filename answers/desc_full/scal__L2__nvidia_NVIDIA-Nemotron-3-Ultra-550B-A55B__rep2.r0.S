.text
.globl scal
.type scal, @function
scal:
    # void scal(long n, double a, double *x)
    # RDI = n, XMM0 = a, RSI = x

    testq   %rdi, %rdi
    jle     .Lend

    # Broadcast scalar 'a' to all 4 lanes of YMM0
    vbroadcastsd %xmm0, %ymm0

    # Check if we have at least 4 elements for vector loop
    cmpq    $4, %rdi
    jl      .Lremainder

.Lvector_loop:
    # Load 4 doubles (32 bytes) from x
    vmovupd (%rsi), %ymm1
    # Multiply by broadcasted 'a'
    vmulpd  %ymm0, %ymm1, %ymm1
    # Store 4 doubles back to x
    vmovupd %ymm1, (%rsi)

    # Advance pointer and counter
    addq    $32, %rsi
    subq    $4, %rdi

    cmpq    $4, %rdi
    jge     .Lvector_loop

.Lremainder:
    # Handle remaining 1, 2, or 3 elements using scalar instructions
    testq   %rdi, %rdi
    je      .Lend

.Lscalar_loop:
    # Load single double
    vmovsd  (%rsi), %xmm1
    # Multiply by scalar 'a' (in low 64 bits of xmm0)
    vmulsd  %xmm0, %xmm1, %xmm1
    # Store single double
    vmovsd  %xmm1, (%rsi)

    addq    $8, %rsi
    decq    %rdi
    jne     .Lscalar_loop

.Lend:
    # Clear upper YMM state to avoid AVX-SSE transition penalties
    vzeroupper
    ret

.size scal, .-scal
