    .text
    .globl axpy
    .type axpy, @function
axpy:
    // Arguments:
    // rdi: n
    // xmm0: a
    // rsi: x
    // rdx: y

    // Broadcast 'a' to all lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    // Calculate the number of 4-element (256-bit) chunks
    movq %rdi, %rcx
    shrq $2, %rcx
    jz .L_remainder

    // Main AVX2 loop for the bulk of the array
.L_loop_4:
    vmovupd (%rsi), %ymm1        // Load 4 doubles from x
    vmovupd (%rdx), %ymm2        // Load 4 doubles from y
    vmulpd %ymm0, %ymm1, %ymm3   // Multiply x by a
    vaddpd %ymm2, %ymm3, %ymm4   // Add to y
    vmovupd %ymm4, (%rdx)        // Store result back to y

    addq $32, %rsi               // Advance x pointer by 4 doubles
    addq $32, %rdx               // Advance y pointer by 4 doubles
    decq %rcx                    // Decrement loop counter
    jnz .L_loop_4

.L_remainder:
    // Handle any remaining elements (up to 3)
    // The number of remaining elements is n % 4
    andq $3, %rdi
    jz .L_done

.L_loop_rem:
    movsd (%rsi), %xmm1          // Load one double from x
    movsd (%rdx), %xmm2          // Load one double from y
    mulsd %xmm0, %xmm1           // Multiply x by a
    addsd %xmm2, %xmm1           // Add to y
    movsd %xmm1, (%rdx)          // Store result back to y

    addq $8, %rsi                // Advance x pointer
    addq $8, %rdx                // Advance y pointer
    decq %rdi                    // Decrement counter
    jnz .L_loop_rem

.L_done:
    ret
