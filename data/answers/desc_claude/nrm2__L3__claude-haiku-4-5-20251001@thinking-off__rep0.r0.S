.globl nrm2
.section .text
nrm2:
    // Arguments:
    // rdi = n (long)
    // rsi = x (const double *)
    // Return value in xmm0 (double)
    
    // Handle edge cases
    test rdi, rdi
    jle .L_error
    
    xorpd xmm0, xmm0        // sum = 0.0 (accumulator for sum of squares)
    xor rax, rax            // i = 0
    
    // Check if we can process 4 elements at once (AVX2)
    cmp rdi, 4
    jl .L_scalar_loop
    
.L_avx2_loop:
    // Process 4 doubles at a time using AVX2
    cmp rax, rdi
    jge .L_avx2_done
    sub rdi, 4              // n_remaining
    
    vmovupd (%rsi, rax, 8), ymm1    // Load 4 doubles: x[i..i+3]
    vmulpd ymm1, ymm1, ymm1         // Square each element
    vaddpd ymm0, ymm0, ymm1         // Add to accumulator (using xmm0's lower 128 bits)
    
    add rax, 4              // i += 4
    cmp rax, rdi
    jl .L_avx2_loop
    
    // Horizontal sum of ymm0
    vextractf128 xmm1, ymm0, 1     // Extract upper 128 bits
    vaddpd xmm0, xmm0, xmm1        // Add upper and lower
    movapd xmm1, xmm0
    shufpd xmm1, xmm1, 1           // Shuffle to get second element
    addsd xmm0, xmm1                // Sum the two doubles
    
    vzeroupper                      // Clear upper YMM bits
    jmp .L_end
    
.L_avx2_done:
    // Horizontal sum of ymm0
    vextractf128 xmm1, ymm0, 1     // Extract upper 128 bits
    vaddpd xmm0, xmm0, xmm1        // Add upper and lower
    movapd xmm1, xmm0
    shufpd xmm1, xmm1, 1           // Shuffle to get second element
    addsd xmm0, xmm1                // Sum the two doubles
    
    vzeroupper                      // Clear upper YMM bits
    jmp .L_end
    
.L_scalar_loop:
    // Process remaining elements one at a time
    cmp rax, rdi
    jge .L_end
    
    movsd (%rsi, rax, 8), xmm1      // Load x[i]
    mulsd xmm1, xmm1                // x[i] * x[i]
    addsd xmm0, xmm1                // sum += x[i] * x[i]
    
    inc rax
    jmp .L_scalar_loop
    
.L_error:
    xorpd xmm0, xmm0                // Return 0.0 for invalid input
    
.L_end:
    // Take square root
    sqrtsd xmm0, xmm0
    ret
