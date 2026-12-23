    .text
    .globl axpy
    .type axpy, @function
axpy:
    // Function prologue (no stack frame needed as we don't use callee-saved registers
    // or modify the stack beyond the return address)
    
    // Arguments at function entry:
    //   rdi = n (long)
    //   xmm0 = a (double)
    //   rsi = x (const double *)
    //   rdx = y (double *)
    
    // Check if n is zero (defensive check, though the prompt says n >= 1)
    test    rdi, rdi
    jz      .Lreturn
    
    // Broadcast scalar 'a' to all 4 lanes of ymm1 (AVX2)
    vbroadcastsd ymm1, xmm0
    
    // Calculate number of vector iterations (n / 4)
    mov     rcx, rdi
    shr     rcx, 2 // rcx = n >> 2 (number of 4-iteration blocks)
    
    // If there are no full blocks (n < 4), jump to scalar loop
    test    rcx, rcx
    jz      .Lscalar_loop_setup

    // --- Vector Loop ---
.Lvector_loop:
    // Load 4 doubles from x and y
    vmovupd ymm2, [rsi] // ymm2 = x[i..i+3]
    vmovupd ymm3, [rdx] // ymm3 = y[i..i+3]
    
    // Compute a * x[i..i+3] + y[i..i+3]
    // Use FMA if available (requires -mfma flag on compiler/assembler),
    // but standard AVX is safer for compatibility: y = a*x + y
    vmulpd  ymm4, ymm1, ymm2 // ymm4 = a * x
    vaddpd  ymm4, ymm4, ymm3 // ymm4 += y
    
    // Store result back to y
    vmovupd [rdx], ymm4
    
    // Advance pointers by 32 bytes (4 * 8 bytes)
    add     rsi, 32
    add     rdx, 32
    
    // Decrement loop counter and jump
    dec     rcx
    jnz     .Lvector_loop
    
.Lscalar_loop_setup:
    // Calculate remainder count: n % 4
    // rdi still holds n
    mov     rcx, rdi
    and     rcx, 3
    jz      .Lfinish
    
.Lscalar_loop:
    // Scalar processing for remainder elements
    // Load x[i] and y[i]
    movsd   xmm2, [rsi] // xmm2 = x[i]
    movsd   xmm3, [rdx] // xmm3 = y[i]
    
    // Compute a * x[i] + y[i]
    vmulsd  xmm4, xmm0, xmm2 // xmm4 = a * x[i]
    vaddsd  xmm4, xmm4, xmm3 // xmm4 += y[i]
    
    // Store result
    movsd   [rdx], xmm4
    
    // Advance pointers by 8 bytes
    add     rsi, 8
    add     rdx, 8
    
    // Decrement remainder counter
    dec     rcx
    jnz     .Lscalar_loop

.Lfinish:
    // Clear upper 128 bits of YMM registers to avoid AVX-SSE transition penalties
    vzeroupper
    
.Lreturn:
    ret
    .size axpy, .-axpy
