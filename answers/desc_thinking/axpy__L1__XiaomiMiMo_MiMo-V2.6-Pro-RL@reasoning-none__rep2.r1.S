    .text
    .globl axpy
    .type axpy, @function
axpy:
    // Arguments (System V AMD64):
    //   rdi:  n
    //   xmm0: a
    //   rsi:  x
    //   rdx:  y
    vzeroupper

    cmpq $0, %rdi
    jle .L_end

    // Broadcast scalar 'a' to all 4 lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    movq %rdi, %rcx          // rcx is the loop counter

    // --- AVX2 Path: 4 doubles per iteration ---
.L_avx_loop:
    cmpq $4, %rcx
    jb .L_sse_loop           // Jump to SSE if < 4 elements remain

    vmovupd (%rsi), %ymm1    // Load x[i..i+3]
    vmovupd (%rdx), %ymm2    // Load y[i..i+3]
    vfmadd231pd %ymm1, %ymm0, %ymm2  // y = a * x + y
    vmovupd %ymm2, (%rdx)

    addq $32, %rsi
    addq $32, %rdx
    subq $4, %rcx
    jmp .L_avx_loop

    // --- SSE2 Path (Tail): 2 doubles per iteration ---
.L_sse_loop:
    cmpq $2, %rcx
    jb .L_scalar_loop

    movsd (%rsi), %xmm1          // x[i]
    mulsd %xmm0, %xmm1           // a * x[i]
    addsd (%rdx), %xmm1          // + y[i]
    movsd %xmm1, (%rdx)

    addq $8, %rsi
    addq $8, %rdx
    subq $1, %rcx

    movsd (%rsi), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rdx), %xmm1
    movsd %xmm1, (%rdx)

    addq $8, %rsi
    addq $8, %rdx
    subq $1, %rcx

    jmp .L_sse_loop

    // --- Scalar Path (Final Tail) ---
.L_scalar_loop:
    testq %rcx, %rcx
    jz .L_end

    movsd (%rsi), %xmm1
    mulsd %xmm0, %xmm1       // a * x[i]
    addsd (%rdx), %xmm1      // + y[i]
    movsd %xmm1, (%rdx)

    addq $8, %rsi
    addq $8, %rdx
    decq %rcx
    jmp .L_scalar_loop

.L_end:
    vzeroupper
    ret

    .size axpy, .-axpy
