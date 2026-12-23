.globl nrm2
.section .text
nrm2:
    // Arguments:
    // rdi = n (long)
    // rsi = x (const double *)
    // Return value in xmm0 (double)
    
    // Handle edge cases
    testq %rdi, %rdi
    jle .L_error
    
    xorpd %xmm0, %xmm0        // sum = 0.0 (accumulator for sum of squares)
    xorq %rax, %rax           // i = 0
    
    // Check if we can process 4 elements at once (AVX2)
    cmpq $4, %rdi
    jl .L_scalar_loop
    
.L_avx2_loop:
    // Process 4 doubles at a time using AVX2
    cmpq %rax, %rdi
    jle .L_avx2_done
    
    vmovupd (%rsi,%rax,8), %ymm1    // Load 4 doubles: x[i..i+3]
    vmulpd %ymm1, %ymm1, %ymm1      // Square each element
    vaddpd %ymm1, %ymm0, %ymm0      // Add to accumulator
    
    addq $4, %rax              // i += 4
    cmpq %rax, %rdi
    jg .L_avx2_loop
    
    // Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1    // Extract upper 128 bits
    vaddpd %xmm1, %xmm0, %xmm0       // Add upper and lower
    movapd %xmm0, %xmm1
    shufpd $1, %xmm1, %xmm1          // Shuffle to get second element
    addsd %xmm1, %xmm0               // Sum the two doubles
    
    vzeroupper                       // Clear upper YMM bits
    jmp .L_end
    
.L_avx2_done:
    // Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1    // Extract upper 128 bits
    vaddpd %xmm1, %xmm0, %xmm0       // Add upper and lower
    movapd %xmm0, %xmm1
    shufpd $1, %xmm1, %xmm1          // Shuffle to get second element
    addsd %xmm1, %xmm0               // Sum the two doubles
    
    vzeroupper                       // Clear upper YMM bits
    jmp .L_end
    
.L_scalar_loop:
    // Process remaining elements one at a time
    cmpq %rax, %rdi
    jle .L_end
    
    movsd (%rsi,%rax,8), %xmm1      // Load x[i]
    mulsd %xmm1, %xmm1              // x[i] * x[i]
    addsd %xmm1, %xmm0              // sum += x[i] * x[i]
    
    incq %rax
    jmp .L_scalar_loop
    
.L_error:
    xorpd %xmm0, %xmm0              // Return 0.0 for invalid input
    
.L_end:
    // Take square root
    sqrtsd %xmm0, %xmm0
    ret
