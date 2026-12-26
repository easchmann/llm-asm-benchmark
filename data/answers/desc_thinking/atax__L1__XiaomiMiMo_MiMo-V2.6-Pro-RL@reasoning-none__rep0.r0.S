    .text
    .globl atax
    .type atax, @function

atax:
    // System V ABI arguments:
    // rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

    // --- Handle m == 0 gracefully (though spec says >= 1) ---
    testq   %rdi, %rdi
    jz      .Ldone

    // --- Step 1: Zero out y (n doubles) ---
    // y is in %r8, n is in %rsi
    movq    %rsi, %r11          // r11 = loop counter n
    movq    %r8,  %r10          // r10 = y pointer
    vpxor   %ymm0, %ymm0, %ymm0 // zero vector

    .Lzero_loop:
        cmpq    $8, %r11
        jb      .Lzero_scalar
        vmovdqu %ymm0, (%r10)
        addq    $32, %r10
        subq    $8, %r11
        jnz     .Lzero_loop
        jmp     .Lzero_done

    .Lzero_scalar:
        movsd   %xmm0, (%r10)
        addq    $8, %r10
        decq    %r11
        jnz     .Lzero_scalar

    .Lzero_done:

    // --- Step 2: Main loop over rows i = 0 to m-1 ---
    xorq    %r10, %r10          // r10 = i (row index)

    .Lrow_loop:
        cmpq    %r10, %rdi
        je      .Ldone

        // --- Compute tmp[i] = sum_j A[i][j] * x[j] ---
        // A[i] is at %rdx + i*n*8
        movq    %r10, %rax
        imulq   %rsi, %rax      // rax = i * n
        leaq    (%rdx, %rax, 8), %r12 // r12 = &A[i][0]
        
        movq    %rsi, %rcx      // rcx = j counter (reuse n)
        vmovsd  .LC_zero(%rip), %xmm1 // xmm1 = accum = 0.0
        movq    %rcx, %r11     // r11 = n (save for later use in step 3)
        
        // Scalar dot product
        movq    %r12, %r13      // r13 = A[i] iter pointer
        movq    %rcx, %rcx      // rcx = n
        
    .Ldot_loop:
        vmovsd  (%r13), %xmm2   // load A[i][j]
        vmulsd  (%rcx_ptr, ???) // wait, x pointer is in %rcx originally... moved it.
        // Need to be careful. Let's reset registers at start of loop to avoid confusion.

    // Rewriting the row loop body for register clarity.
    // rdi = m, rsi = n, rdx = A_base, rcx = x_base, r8 = y_base, r9 = tmp_base
    // r10 = i (row index)

.Lrow_loop_reset:
    cmpq    %r10, %rdi
    je      .Ldone

    // rax = i * n
    movq    %r10, %rax
    imulq   %rsi, %rax

    // Get A row pointer in r11: A + i*n*8
    leaq    (%rdx, %rax, 8), %r11
    
    // Get tmp[i] address
    leaq    (%r9, %r10, 8), %r12

    // Accumulator for dot product
    vmovsd  .LC_zero(%rip), %xmm0
    movq    $0, %rax            // j = 0

    // Vectorized dot product logic would be nice, but scalar is safer/cleaner 
    // for "no assumptions" unless we want huge blocks. 
    // Let's do a fused multiply-add loop.
    
.Ldot_scal:
    cmpq    %rax, %rsi
    je      .Ldot_done
    
    vmovsd  (%r11, %rax, 8), %xmm1 // A[i][j]
    vmulsd  (%rcx, %rax, 8), %xmm1 // * x[j]
    vaddsd  %xmm1, %xmm0, %xmm0    // += 
    
    incq    %rax
    jmp     .Ldot_scal

.Ldot_done:
    // Store tmp[i]
    vmovsd  %xmm0, (%r12)
    
    // --- Step 3: Update y using tmp[i] ---
    // y[j] += A[i][j] * tmp[i]
    // We can vectorize this using Broadcast + FMA
    
    vbroadcastsd %xmm0, %ymm2  // ymm2 = tmp[i] repeated
    
    movq    $0, %rax           // j = 0

.Ly_update_vec:
    movq    %rsi, %r13
    subq    %rax, %r13         // remaining = n - j
    cmpq    $8, %r13
    jb      .Ly_update_scal

    // Load A[i][j ... j+7]
    vmovupd (%r11, %rax, 8), %ymm1
    // Load y[j ... j+7]
    vmovupd (%r8,  %rax, 8), %ymm0
    
    // y = A[i] * tmp[i] + y
    vfmadd231pd %ymm2, %ymm1, %ymm0 
    
    vmovupd %ymm0, (%r8, %rax, 8)
    
    addq    $8, %rax
    jmp     .Ly_update_vec

.Ly_update_scal:
    cmpq    %rax, %rsi
    je      .Lnext_row
    
    vmovsd  (%r11, %rax, 8), %xmm1 // A[i][j]
    vmulsd  %xmm0, %xmm1, %xmm1    // * tmp[i]
    vmovsd  (%r8, %rax, 8), %xmm2  // y[j]
    vaddsd  %xmm1, %xmm2, %xmm2    // +
    vmovsd  %xmm2, (%r8, %rax, 8)  // store
    
    incq    %rax
    jmp     .Ly_update_scal

.Lnext_row:
    incq    %r10                // i++
    jmp     .Lrow_loop_reset

.Ldone:
    ret

    .section .rodata
.LC_zero:
    .double 0.0
