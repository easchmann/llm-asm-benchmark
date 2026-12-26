.globl trmm
.type trmm, @function
trmm:
    // Prologue: save callee-saved registers
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    pushq   %rbp

    // Broadcast alpha to ymm0
    vbroadcastsd  %xmm0, %ymm0

    // Compute strides: stride_A = m*8, stride_B = n*8
    leaq    (,%rdi,8), %r12          // r12 = m * 8 (stride_A)
    leaq    (,%rsi,8), %r13          // r13 = n * 8 (stride_B)

    // Outer loop over i (rows of B)
    xorq    %r8, %r8                 // i = 0
.loop_i:
    cmpq    %rdi, %r8
    jge     .end_i

    // base_A_col_i = A + i*8
    leaq    (%rdx,%r8,8), %r14

    // k_start = i + 1
    leaq    1(%r8), %r10
    cmpq    %rdi, %r10
    jge     .multiply_row_i_by_alpha  // if i+1 >= m, no k loop

    // base_B_row_k_start = B + (i+1)*stride_B
    movq    %r10, %rax
    imulq   %r13, %rax               // rax = (i+1)*n*8
    leaq    (%rcx,%rax), %r15        // r15 = B + (i+1)*n*8

    // Loop over j in blocks of 16 columns (4 chunks of 4)
    xorq    %r9, %r9                 // j = 0
.loop_j_block:
    // Check if at least 16 columns remain
    leaq    16(%r9), %rax
    cmpq    %rsi, %rax
    jg      .end_j_block_normal      // not enough for a full block

    // Initialize 4 accumulators to zero
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4

    // Setup pointers for k loop
    // pA_start = base_A_col_i + (i+1)*stride_A
    movq    %r14, %r11
    movq    %r10, %rax
    imulq   %r12, %rax               // rax = (i+1)*m*8
    addq    %rax, %r11               // r11 = pA_start

    // pB_row_start = base_B_row_k_start + j*8
    leaq    (%r15,%r9,8), %rbx       // rbx = pB_row_start (j offset added)

    // k loop: k from i+1 to m-1
    movq    %r10, %rbp               // k = i+1 (save in rbp)
.loop_k:
    cmpq    %rdi, %rbp
    jge     .end_k

    // Load A[k][i] and broadcast
    vbroadcastsd  (%r11), %ymm5

    // Load 4 chunks of B[k] and FMA
    vmovupd (%rbx), %ymm6
    vfmadd231pd   %ymm5, %ymm6, %ymm1

    vmovupd 32(%rbx), %ymm6
    vfmadd231pd   %ymm5, %ymm6, %ymm2

    vmovupd 64(%rbx), %ymm6
    vfmadd231pd   %ymm5, %ymm6, %ymm3

    vmovupd 96(%rbx), %ymm6
    vfmadd231pd   %ymm5, %ymm6, %ymm4

    // Increment pointers and k
    addq    %r12, %r11               // pA += stride_A
    addq    %r13, %rbx               // pB_row += stride_B
    incq    %rbp
    jmp     .loop_k

.end_k:
    // Finalize the 4 chunks: load B[i][j + c*4], add accumulators, multiply by alpha, store
    // B[i] row start = B + i*stride_B
    movq    %r8, %rax
    imulq   %r13, %rax
    leaq    (%rcx,%rax), %rax        // rax = B + i*n*8

    // Compute base address for this j-block in row i
    leaq    (%rax,%r9,8), %rbx       // rbx = B[i] + j*8

    // Chunk 0 (columns j..j+3)
    vmovupd (%rbx), %ymm6
    vaddpd  %ymm1, %ymm6, %ymm6
    vmulpd  %ymm0, %ymm6, %ymm6
    vmovupd %ymm6, (%rbx)

    // Chunk 1 (columns j+4..j+7)
    vmovupd 32(%rbx), %ymm6
    vaddpd  %ymm2, %ymm6, %ymm6
    vmulpd  %ymm0, %ymm6, %ymm6
    vmovupd %ymm6, 32(%rbx)

    // Chunk 2 (columns j+8..j+11)
    vmovupd 64(%rbx), %ymm6
    vaddpd  %ymm3, %ymm6, %ymm6
    vmulpd  %ymm0, %ymm6, %ymm6
    vmovupd %ymm6, 64(%rbx)

    // Chunk 3 (columns j+12..j+15)
    vmovupd 96(%rbx), %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vmulpd  %ymm0, %ymm6, %ymm6
    vmovupd %ymm6, 96(%rbx)

    // Next block
    addq    $16, %r9
    jmp     .loop_j_block

.end_j_block_normal:
    // Handle remainder columns (less than 16)
    cmpq    %r9, %rsi
    jle     .next_i                  // no remainder

.remainder_loop:
    // Scalar processing for column j = r9
    vxorpd  %xmm1, %xmm1, %xmm1      // sum = 0

    // k loop for this column
    leaq    1(%r8), %rbp             // k = i+1
    // pA = base_A_col_i + k*stride_A
    movq    %r14, %r11
    movq    %rbp, %rax
    imulq   %r12, %rax
    addq    %rax, %r11
    // pB = B + k*stride_B + j*8
    movq    %rbp, %rax
    imulq   %r13, %rax
    leaq    (%rcx,%rax), %rbx        // rbx = B + k*stride_B
    leaq    (%rbx,%r9,8), %rbx       // rbx = B[k] + j*8

.remainder_k_loop:
    cmpq    %rdi, %rbp
    jge     .end_remainder_k

    vmovsd  (%r11), %xmm2            // A[k][i]
    vmovsd  (%rbx), %xmm3            // B[k][j]
    vfmadd231sd %xmm2, %xmm3, %xmm1  // sum += A[k][i] * B[k][j]

    addq    %r12, %r11
    addq    %r13, %rbx
    incq    %rbp
    jmp     .remainder_k_loop

.end_remainder_k:
    // Load B[i][j], add sum, multiply by alpha, store
    movq    %r8, %rax
    imulq   %r13, %rax
    leaq    (%rcx,%rax), %rbx        // rbx = B + i*stride_B
    leaq    (%rbx,%r9,8), %rbx       // rbx = B[i] + j*8
    vmovsd  (%rbx), %xmm3
    vaddsd  %xmm1, %xmm3, %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%rbx)

    incq    %r9
    cmpq    %r9, %rsi
    jl      .remainder_loop

.next_i:
    incq    %r8
    jmp     .loop_i

// Special case: last row (i = m-1) -> just multiply row by alpha
.multiply_row_i_by_alpha:
    // B[i] row start
    movq    %r8, %rax
    imulq   %r13, %rax
    leaq    (%rcx,%rax), %rax        // rax = B + i*n*8

    xorq    %r9, %r9                 // j = 0
.mul_loop:
    // Process 4 columns at a time if possible
    leaq    4(%r9), %rbp
    cmpq    %rsi, %rbp
    jg      .mul_scalar

    // Compute address for this chunk
    leaq    (%rax,%r9,8), %r10
    vmovupd (%r10), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r10)
    addq    $4, %r9
    jmp     .mul_loop

.mul_scalar:
    cmpq    %r9, %rsi
    jle     .next_i
    // Compute address for scalar
    leaq    (%rax,%r9,8), %r10
    vmovsd  (%r10), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10)
    incq    %r9
    jmp     .mul_scalar

.end_i:
    // Epilogue: restore callee-saved registers
    vzeroupper
    popq    %rbp
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret
.size trmm, .-trmm
