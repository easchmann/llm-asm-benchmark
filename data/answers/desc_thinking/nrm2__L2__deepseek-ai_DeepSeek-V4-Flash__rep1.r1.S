    .text
    .globl nrm2
    .type nrm2, @function

// double nrm2(long n, const double *x)
// Compute Euclidean norm of vector x of length n.
nrm2:
    // Arguments:
    //   rdi = n
    //   rsi = x

    // Special case: n == 0 (not required but safe)
    test    %rdi, %rdi
    jz      .Lzero

    // Use ymm0 to accumulate squared sum
    vxorpd  %ymm0, %ymm0, %ymm0      // sum = 0.0

    // Process 4 elements at a time if possible
    mov     %rdi, %rax               // rax = n
    shr     $2, %rax                 // number of 4-element chunks
    jz      .Ltail4                   // if < 4 elements, go to tail

    // Main loop: 4 elements per iteration
    .Lloop:
        vmovupd (%rsi), %ymm1        // load 4 doubles
        vmulpd  %ymm1, %ymm1, %ymm1  // square each
        vaddpd  %ymm1, %ymm0, %ymm0  // accumulate
        addq    $32, %rsi            // advance pointer by 4 doubles
        decq    %rax
        jnz     .Lloop

    // Horizontal sum of ymm0 into a scalar
    vextractf128 $1, %ymm0, %xmm1    // high 128 bits -> xmm1
    vaddpd  %xmm1, %xmm0, %xmm0      // add low+high halves
    vhaddpd %xmm0, %xmm0, %xmm0      // horizontal add within 128-bit lane
    vmovapd %xmm0, %xmm2             // copy to xmm2 for rounding

    // Now handle remaining 0..3 elements
    .Ltail4:
        mov     %rdi, %rax
        and     $3, %rax             // remainder % 4
        jz      .Ldone               // if remainder == 0, done

        // Process remainder elements one by one
        .Ltail_loop:
            vmovsd  (%rsi), %xmm1
            vmulsd  %xmm1, %xmm1, %xmm1
            vaddsd  %xmm1, %xmm2, %xmm2
            addq    $8, %rsi
            decq    %rax
            jnz     .Ltail_loop

    .Ldone:
        // xmm2 has the sum of squares
        vsqrtsd %xmm2, %xmm2, %xmm0  // sqrt
        ret

.Lzero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret
.size nrm2, .-nrm2
