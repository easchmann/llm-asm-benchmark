.text
.globl gemm
.type gemm, @function
gemm:
    // Prologue: save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Load integer arguments
    // ni: %rdi, nj: %rsi, nk: %rdx
    movq    %rdi, %r12          // %r12 = ni (loop limit)
    movq    %rsi, %r13          // %r13 = nj (loop limit)
    movq    %rdx, %r14          // %r14 = nk (loop limit)

    // Load pointer arguments
    // C: %r8, A: %r9, B: 16(%rbp)
    movq    16(%rbp), %r10      // %r10 = B base address

    // Broadcast alpha and beta to YMM registers
    vbroadcastsd  %xmm0, %ymm0  // %ymm0 = alpha
    vbroadcastsd  %xmm1, %ymm1  // %ymm1 = beta

    // Compute byte strides (elements * 8)
    movq    %r13, %rax
    shlq    $3, %rax
    movq    %rax, %r15          // %r15 = nj8 (byte stride for columns)

    // Initialize row pointers
    movq    %r8, %r11           // %r11 = C_row (current row of C)
    movq    %r9, %rcx           // %rcx = A_row (current row of A)

    // Outer loop over i (rows of C and A)
    xorq    %rax, %rax          // %rax = i = 0
.loop_i:
    cmpq    %r12, %rax
    jge     .end_i

    // --- Scale C[i][:] by beta ---
    movq    %r13, %rdi          // %rdi = nj
    shrq    $2, %rdi            // %rdi = nj / 4 (vector iterations)
    xorq    %rdx, %rdx          // %rdx = j (element index)
    testq   %rdi, %rdi
    jz      .scale_remainder

.scale_vector:
    vmovupd (%r11,%rdx,8), %ymm2    // Load C[i][j:j+3]
    vmulpd  %ymm1, %ymm2, %ymm2     // Multiply by beta
    vmovupd %ymm2, (%r11,%rdx,8)    // Store back
    addq    $4, %rdx
    decq    %rdi
    jnz     .scale_vector

.scale_remainder:
    movq    %r13, %rdi
    andq    $3, %rdi                // %rdi = nj % 4
    jz      .scale_done
.scale_scalar:
    movsd   (%r11,%rdx,8), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, (%r11,%rdx,8)
    incq    %rdx
    decq    %rdi
    jnz     .scale_scalar
.scale_done:

    // --- Loop over k (columns of A / rows of B) ---
    xorq    %rdi, %rdi          // %rdi = k = 0
    movq    %r10, %rbx          // %rbx = B_row (current row of B)

.loop_k:
    cmpq    %r14, %rdi
    jge     .end_k

    // Load A[i][k] and compute alpha * A[i][k]
    vmovsd  (%rcx,%rdi,8), %xmm5    // Load scalar A[i][k]
    vbroadcastsd %xmm5, %ymm5       // Broadcast to 4 lanes
    vmulpd  %ymm0, %ymm5, %ymm2     // %ymm2 = alpha * A[i][k] (4 copies)

    // --- Inner loop over j (columns of C and B) ---
    xorq    %rdx, %rdx          // %rdx = j = 0
    movq    %r13, %rsi          // %rsi = nj
    shrq    $2, %rsi            // %rsi = nj / 4
    testq   %rsi, %rsi
    jz      .k_remainder

.k_vector:
    vmovupd (%r11,%rdx,8), %ymm3    // Load C[i][j:j+3]
    vmovupd (%rbx,%rdx,8), %ymm4    // Load B[k][j:j+3]
    vfmadd231pd %ymm2, %ymm4, %ymm3 // C += (alpha*A_ik) * B
    vmovupd %ymm3, (%r11,%rdx,8)    // Store C[i][j:j+3]
    addq    $4, %rdx
    decq    %rsi
    jnz     .k_vector

.k_remainder:
    movq    %r13, %rsi
    andq    $3, %rsi                // %rsi = nj % 4
    jz      .k_done
.k_scalar:
    movsd   (%r11,%rdx,8), %xmm3    // Load C[i][j]
    movsd   (%rbx,%rdx,8), %xmm4    // Load B[k][j]
    vfmadd231sd %xmm2, %xmm4, %xmm3 // C += alpha*A_ik * B (scalar)
    movsd   %xmm3, (%r11,%rdx,8)    // Store C[i][j]
    incq    %rdx
    decq    %rsi
    jnz     .k_scalar

.k_done:
    incq    %rdi                    // k++
    addq    %r15, %rbx              // B_row += nj8 (next row of B)
    jmp     .loop_k

.end_k:

    // Advance to next row i
    incq    %rax                    // i++
    addq    %r15, %r11              // C_row += nj8
    leaq    (%rcx,%r14,8), %rcx     // A_row += nk*8 (nk in %r14)
    jmp     .loop_i

.end_i:

    // Epilogue: restore registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm
