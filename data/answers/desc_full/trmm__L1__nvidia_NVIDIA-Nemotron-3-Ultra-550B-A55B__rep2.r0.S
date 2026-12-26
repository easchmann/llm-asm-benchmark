.globl trmm
.type trmm, @function
trmm:
    // Prologue: save callee-saved registers
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Broadcast alpha to ymm0
    vbroadcastsd  %xmm0, %ymm0

    // Compute strides: stride_A = m*8, stride_B = n*8
    leaq    (%rdi,%rdi,4), %r12      // r12 = m*5? Wait, need m*8. Let's do: leaq (%rdi,%rdi,4) is 5*m. Better: leaq (,%rdi,8), %r12
    leaq    (,%rdi,8), %r12          // r12 = m * 8
    leaq    (,%rsi,8), %r13          // r13 = n * 8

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
    leaq    (%r15,%r9,8), %rax       // rax = pB_row_start

    // k loop: k from i+1 to m-1
    movq    %r10, %r10               // k = i+1 (already in r10)
.loop_k:
    cmpq    %rdi, %r10
    jge     .end_k

    // Load A[k][i] and broadcast
    vbroadcastsd  (%r11), %ymm5

    // Load 4 chunks of B[k] and FMA
    vmovupd (%rax), %ymm6
    vfmadd231pd   %ymm5, %ymm6, %ymm1

    vmovupd 32(%rax), %ymm6
    vfmadd231pd   %ymm5, %ymm6, %ymm2

    vmovupd 64(%rax), %ymm6
    vfmadd231pd   %ymm5, %ymm6, %ymm3

    vmovupd 96(%rax), %ymm6
    vfmadd231pd   %ymm5, %ymm6, %ymm4

    // Increment pointers and k
    addq    %r12, %r11               // pA += stride_A
    addq    %r13, %rax               // pB_row += stride_B
    incq    %r10
    jmp     .loop_k

.end_k:
    // Finalize the 4 chunks: load B[i][j + c*4], add accumulators, multiply by alpha, store
    // B[i] row start = B + i*stride_B
    movq    %r8, %rax
    imulq   %r13, %rax
    leaq    (%rcx,%rax), %rax        // rax = B + i*n*8

    // Chunk 0 (columns j..j+3)
    vmovupd (%rax,%r9,8), %ymm6
    vaddpd  %ymm1, %ymm6, %ymm6
    vmulpd  %ymm0, %ymm6, %ymm6
    vmovupd %ymm6, (%rax,%r9,8)

    // Chunk 1 (columns j+4..j+7)
    vmovupd 32(%rax,%r9,8), %ymm6
    vaddpd  %ymm2, %ymm6, %ymm6
    vmulpd  %ymm0, %ymm6, %ymm6
    vmovupd %ymm6, 32(%rax,%r9,8)

    // Chunk 2 (columns j+8..j+11)
    vmovupd 64(%rax,%r9,8), %ymm6
    vaddpd  %ymm3, %ymm6, %ymm6
    vmulpd  %ymm0, %ymm6, %ymm6
    vmovupd %ymm6, 64(%rax,%r9,8)

    // Chunk 3 (columns j+12..j+15)
    vmovupd 96(%rax,%r9,8), %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vmulpd  %ymm0, %ymm6, %ymm6
    vmovupd %ymm6, 96(%rax,%r9,8)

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
    leaq    1(%r8), %r10             // k = i+1
    // pA = base_A_col_i + k*stride_A
    movq    %r14, %r11
    movq    %r10, %rax
    imulq   %r12, %rax
    addq    %rax, %r11
    // pB = B + k*stride_B + j*8
    movq    %r10, %rax
    imulq   %r13, %rax
    leaq    (%rcx,%rax,%r9,8), %rax

.remainder_k_loop:
    cmpq    %rdi, %r10
    jge     .end_remainder_k

    vmovsd  (%r11), %xmm2            // A[k][i]
    vmovsd  (%rax), %xmm3            // B[k][j]
    vfmadd231sd %xmm2, %xmm3, %xmm1  // sum += A[k][i] * B[k][j]

    addq    %r12, %r11
    addq    %r13, %rax
    incq    %r10
    jmp     .remainder_k_loop

.end_remainder_k:
    // Load B[i][j], add sum, multiply by alpha, store
    movq    %r8, %rax
    imulq   %r13, %rax
    leaq    (%rcx,%rax,%r9,8), %rax
    vmovsd  (%rax), %xmm3
    vaddsd  %xmm1, %xmm3, %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%rax)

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
    leaq    4(%r9), %r10
    cmpq    %rsi, %r10
    jg      .mul_scalar

    vmovupd (%rax,%r9,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rax,%r9,8)
    addq    $4, %r9
    jmp     .mul_loop

.mul_scalar:
    cmpq    %r9, %rsi
    jle     .next_i
    vmovsd  (%rax,%r9,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax,%r9,8)
    incq    %r9
    jmp     .mul_scalar

.end_i:
    // Epilogue: restore callee-saved registers
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret
.size trmm, .-trmm
