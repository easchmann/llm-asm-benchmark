.globl axpy

axpy:
    // rdi = n, xmm0 = a, rsi = x, rdx = y
    // vector loop processes 4 doubles at a time using AVX
    movq    %rdi, %r8
    shrq    $2, %r8          // r8 = n / 4 (vector count)
    movq    %rdi, %r9
    andq    $3, %r9          // r9 = n % 4 (remainder)

    xorq    %r10, %r10       // index counter (in elements)
    testq   %r8, %r8
    jz      .scalar_loop     // if vector_count == 0, skip

.vector_loop:
    vmovupd (%rsi, %r10, 8), %ymm1   // load 4 x[i]
    vmovupd (%rdx, %r10, 8), %ymm2   // load 4 y[i]
    vmulpd  %ymm0, %ymm1, %ymm3      // ymm3 = a * x[i]
    vaddpd  %ymm3, %ymm2, %ymm2      // ymm2 = a*x[i] + y[i]
    vmovupd %ymm2, (%rdx, %r10, 8)   // store back to y
    addq    $4, %r10
    decq    %r8
    jnz     .vector_loop

.scalar_loop:
    testq   %r9, %r9
    jz      .done
    movsd   (%rsi, %r10, 8), %xmm1   // load x[i]
    mulsd   %xmm0, %xmm1             // xmm1 = a * x[i]
    movsd   (%rdx, %r10, 8), %xmm2   // load y[i]
    addsd   %xmm1, %xmm2             // xmm2 = a*x[i] + y[i]
    movsd   %xmm2, (%rdx, %r10, 8)   // store back
    incq    %r10
    decq    %r9
    jnz     .scalar_loop

.done:
    vzeroupper
    ret
