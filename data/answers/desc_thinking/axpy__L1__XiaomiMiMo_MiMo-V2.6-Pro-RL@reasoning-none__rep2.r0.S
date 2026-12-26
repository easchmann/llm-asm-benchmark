    .text
    .globl axpy
    .type axpy, @function
axpy:
    // Arguments:
    //   rdi: n
    //   xmm0: a
    //   rsi: x
    //   rdx: y

    // Handle edge case: n <= 0
    cmpq $0, %rdi
    jle .L_end

    // Broadcast scalar 'a' to all 4 lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    movq %rdi, %rcx          // rcx is the loop counter

    // Check if we can use AVX (256-bit) processing
    // Requires CPUID feature flag check if targeting generic CPUs.
    // For modern x86-64 Linux targets, AVX is commonly assumed.
    // If strict SSE2-only is required, the .L_sse_loop should be used directly.

    // --- AVX2 Path ---
    // Process 4 doubles per iteration
.L_avx_loop:
    cmpq $4, %rcx
    jb .L_sse_loop           // Jump to SSE if < 4 elements remain

    // Load x[i..i+3]
    vmovupd (%rsi), %ymm1    
    // Load y[i..i+3]
    vmovupd (%rdx), %ymm2    
    
    // y = a * x + y
    vfmadd231pd %ymm1, %ymm0, %ymm2
    
    // Store result back to y
    vmovupd %ymm2, (%rdx)

    addq $32, %rsi
    addq $32, %rdx
    subq $4, %rcx
    jmp .L_avx_loop

    // --- SSE2 Path (Tail) ---
    // Process 2 doubles per iteration
.L_sse_loop:
    cmpq $2, %rcx
    jb .L_scalar_loop

    movsd (%rsi), %xmm1
    // Use 128-bit load for y to handle the pair efficiently, 
    // but strictly we only need simd since elements are contiguous.
    // However, to remain safely SSE2 compatible for the tail logic:
    
    movsd (%rdx), %xmm2
    movsd (%rsi), %xmm1      // Reload x low
    
    // Since we are processed pairs, let's use the xmm0 broadcast or simply scalar MACSEQ.
    // Actually, simple scalar FMA behavior works for the tail too.
    
    mulsd %xmm0, %xmm1       // (Low a) * x[0] -- Wait, we need the original 'a' if we didn't broadcast.
    
    // Logic recovery: We broadcasted 'a' to ymm0 in the beginning.
    // We need the low 64 bits of ymm0 (which is a) for scalar/SSE ops.
    
    mulsd %xmm0, %xmm1
    addsd %xmm2, %xmm1
    movsd %xmm1, (%rdx)
    
    // Process second element manually to avoid complex shuffling in SSE2 for short tails
    addq $8, %rsi
    addq $8, %rdx
    subq $1, %rcx
    
    // Loop back for remaining scalar/single elements
    jmp .L_scalar_loop

    // --- Scalar Path (Final Tail) ---
.L_scalar_loop:
    testq %rcx, %rcx
    jz .L_end

    // Process 1 double
    movsd (%rsi), %xmm1
    mulsd %xmm0, %xmm1       // a * x[i]
    addsd (%rdx), %xmm1      // + y[i]
    movsd %xmm1, (%rdx)

    addq $8, %rsi
    addq $8, %rdx
    decq %rcx
    jmp .L_scalar_loop

.L_end:
    // Clean up upper YMM registers to avoid frequency downclocking penalties on Intel CPUs
    vzeroupper
    ret

    .size axpy, .-axpy
