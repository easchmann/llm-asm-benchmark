    .text
    .globl mvt
    .type mvt, @function
mvt:
    // rdi = n
    // rsi = x1
    // rdx = x2
    // rcx = y_1
    // r8 = y_2
    // r9 = A

    testq %rdi, %rdi
    jle .L_epilogue

    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Base pointers
    movq %rdi, %r10          // n
    movq %rsi, %r11          // x1
    movq %rdx, %r12          // x2
    movq %rcx, %r13          // y_1
    movq %r8,  %r14          // y_2
    movq %r9,  %r15          // A

    // Precompute stride in bytes: n * 8
    imulq $8, %r10, %rax     // rax = n * 8

    // Outer loop i
    xorq %r9, %r9            // i = 0

.L_outer_loop:
    // Load x1[i] and x2[i] into xmm0 and xmm1
    vmovsd (%r11, %r9, 8), %xmm0
    vmovsd (%r12, %r9, 8), %xmm1

    // Setup pointers for inner loop j
    // Phase 1: A[i*n + j], y_1[j]
    // Address A[i*n + j] = base + i*n*8 + j*8
    // We can keep running pointer for row.
    imulq %r10, %r9, %rdx    // rdx = i * n
    leaq (%r15, %rdx, 8), %rsi // rsi = &A[i*n] (ptr for Phase 1)
    
    // Phase 2: A[j*n + i], y_2[j]
    // Address A[j*n + i] = base + j*n*8 + i*8
    // Fixed part: base + i*8
    leaq (%r15, %r9, 8), %rdx  // rdx = &A[i] (ptr for Phase 2, j=0)
    // The step for Phase 2 is n*8 (rax)

    movq %r13, %rcx          // rcx = &y_1[0]
    movq %r14, %r8           // r8  = &y_2[0]

    movq %r10, %r8           // j counter (use r8, re-assign r8 base later? No, save y_2 base)
    // Wait, r8 is y_2 base. Let's use stack or r12/r11 for accumulators?
    // We already used r12 for x2 base.
    
    // Let's do scalar loop unrolled.
    // We can verify unrolling is simpler and robust.
    
    // Inner loop j
    movq %r10, %r8           // count = n
    // r8 is now counter.
    // r14 is y_2 ptr.
    
    cmpq $4, %r8
    jl .L_inner_scalar

.L_inner_vec:                /* Processing 4 elements at a time */
    // Phase 1 (Vectorized)
    // Load 4 A[i*n+j]
    vmovupd (%rsi), %ymm2
    // Load 4 y_1[j]
    vmovupd (%rcx), %ymm3
    // Mul
    vmulpd %ymm2, %ymm3, %ymm2
    // Add to accumulator xmm0
    // We need to sum the 4 elements of ymm2 and add to xmm0.
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2  // 2 doubles left
    vhaddpd %xmm2, %xmm2, %xmm2 // 1 double left (sum of 4)
    vaddsd %xmm2, %xmm0, %xmm0  // Accumulate

    // Phase 2 (Scalar/Dual Unrolled - Vectorizing column access is messy)
    // Access A[j*n+i], A[(j+1)*n+i], ...
    // Base is rdx.
    // Stride is rax (n*8)
    
    // j=0
    vmovsd (%rdx), %xmm2
    vmulsd (%r14), %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    
    // j=1
    vmovsd (%rdx, %rax), %xmm2
    vmulsd 8(%r14), %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1

    // j=2
    vmovsd (%rdx, %rax, 2), %xmm2
    vmulsd 16(%r14), %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1

    // j=3
    leaq (%rdx, %rax, 4), %r15_temp? 
    // Address = rdx + 3*stride
    leaq (%rdx, %rax), %r15     // rdx + n*8
    addq %rax, %r15             // rdx + 2*n*8
    vmovsd (%rdx, %rax, 2), %xmm2
    addq %rax, %r15             // rdx + 3*n*8
    vmovsd (%r15), %xmm2
    vmulsd 24(%r14), %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1

    // Update pointers
    addq $32, %rsi             // A row ptr += 32
    addq $32, %rcx             // y_1 ptr += 32
    addq $32, %r14             // y_2 ptr += 32
    // Update rdx to point to A[(j+4)*n + i]
    // cur rdx is A[j*n+i]. We want A[(j+4)*n+i].
    // Offset difference = 4 * n * 8 = 32n ? No.
    // diff = 4 * stride = 4 * rax.
    // rdx was &, so rdx += 4*rax.
    leaq (%rdx, %rax, 4), %rdx
    
    subq $4, %r8
    cmpq $4, %r8
    jge .L_inner_vec

.L_inner_scalar:
    testq %r8, %r8
    jle .L_process_done

.L_scalar_loop:
    // Phase 1
    vmovsd (%rsi), %xmm2
    vmulsd (%rcx), %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0

    // Phase 2
    vmovsd (%rdx), %xmm2
    vmulsd (%r14), %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1

    addq $8, %rsi
    addq $8, %rcx
    addq $8, %r14
    addq %rax, %rdx
    
    decq %r8
    jnz .L_scalar_loop

.L_process_done:
    // Store results
    vmovsd %xmm0, (%r11, %r9, 8)
    vmovsd %xmm1, (%r12, %r9, 8)

    // Next i
    incq %r9
    cmpq %r10, %r9
    jl .L_outer_loop

    popq %r15
    popq %r14
    popq %r13
    popq %r12

.L_epilogue:
    ret
