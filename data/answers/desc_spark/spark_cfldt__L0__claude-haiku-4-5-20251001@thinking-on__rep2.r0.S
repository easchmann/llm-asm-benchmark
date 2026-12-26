.section .rodata
    .align 8
    one:
        .double 1.0
    .align 16
    abs_mask_double:
        .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff
    dbl_max:
        .quad 0x7fefffffffffffff

.section .text
.globl spark_cfldt
.align 16
spark_cfldt:
    // Input:
    // rdi: n (number of cells)
    // rsi: q (const double *) - primitive state array
    // xmm0: dx (cell spacing)
    // xmm1: cfl (CFL number)
    // Output: xmm0 = result double
    
    // Calculate inv = 1.0 / dx
    movsd   one(%rip), %xmm2
    divsd   %xmm0, %xmm2        // xmm2 = 1.0 / dx
    
    // maxrate = 0.0
    xorpd   %xmm3, %xmm3        // xmm3 = maxrate
    
    // Check if n <= 0 (guaranteed >= 1, but safe check)
    test    %rdi, %rdi
    jle     .return_result
    
    xor     %rax, %rax          // i = 0
    
.loop:
    cmp     %rdi, %rax
    jge     .return_result
    
    // Compute c = q + 7*i (offset in bytes: 7*8 = 56)
    mov     %rax, %rcx
    imul    $56, %rcx            // rcx = 56*i
    add     %rsi, %rcx           // rcx = q + 56*i
    
    // Load cell values from memory
    // c[DENS=0], c[VELX=1], c[PRES=4], c[GAMC=5]
    movsd   (%rcx), %xmm4        // xmm4 = density
    movsd   8(%rcx), %xmm5       // xmm5 = velocity x
    movsd   32(%rcx), %xmm6      // xmm6 = pressure
    movsd   40(%rcx), %xmm7      // xmm7 = gamma
    
    // u = abs(c[VELX])
    movsd   %xmm5, %xmm8
    andpd   abs_mask_double(%rip), %xmm8  // Clear sign bit
    
    // Compute sound speed: sqrt(gamma * pressure / density)
    movsd   %xmm7, %xmm9
    mulsd   %xmm6, %xmm9        // xmm9 = gamma * pressure
    divsd   %xmm4, %xmm9        // xmm9 = (gamma * pressure) / density
    sqrtsd  %xmm9, %xmm9        // xmm9 = sqrt(...)
    
    // rate = (u + sound_speed) * inv
    addsd   %xmm8, %xmm9        // xmm9 = u + sound_speed
    mulsd   %xmm2, %xmm9        // xmm9 = rate
    
    // Update maxrate if rate > maxrate
    // comisd dest, src: computes dest - src
    // Sets CF=1 if dest < src (i.e., maxrate < rate)
    comisd  %xmm3, %xmm9
    jae     .skip_update        // Jump if maxrate >= rate
    movsd   %xmm9, %xmm3
    
.skip_update:
    inc     %rax
    jmp     .loop
    
.return_result:
    // Return cfl / maxrate if maxrate != 0.0, else DBL_MAX
    xorpd   %xmm0, %xmm0
    comisd  %xmm0, %xmm3        // Compare 0.0 with maxrate
    je      .return_inf
    
    // Return cfl / maxrate
    movsd   %xmm1, %xmm0
    divsd   %xmm3, %xmm0
    ret
    
.return_inf:
    // Return DBL_MAX
    movsd   dbl_max(%rip), %xmm0
    ret
