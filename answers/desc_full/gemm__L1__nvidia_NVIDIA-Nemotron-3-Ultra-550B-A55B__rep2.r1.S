.text
.globl gemm
.type gemm, @function
gemm:
    // Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Load integer arguments
    // ni: %rdi, nj: %rsi, nk: %rdx
    movq    %rdi, %r12          // %r12 = ni
    movq    %rsi, %r13          // %r13 = nj
    movq    %rdx, %r14          // %r14 = nk

    // Load pointer arguments (System V AMD64 ABI)
    // C: %rcx, A: %r8, B: %r9
    movq    %rcx, %r15          // %r15 = C base
    movq    %r8, %rbx           // %rbx = A base
    movq    %r9, %rbp           // %rbp = B base

    // Broadcast alpha and beta to YMM registers
    // alpha: %xmm0, beta: %xmm1
    vbroadcastsd  %xmm0, %ymm0  // %ymm0 = alpha (4 copies)
    vbroadcastsd  %xmm1, %ymm1  // %ymm1 = beta (4 copies)

    // Compute byte strides
    movq    %r13, %r10
    shlq    $3, %r10            // %r10 = nj8 = nj * 8 (column stride in bytes)
    movq    %r14, %r11
    shlq    $3, %r11            // %r11 = nk8 = nk * 8 (row stride of A in bytes)

    // Initialize row pointers for current i
    movq    %r15, %r8           // %r8 = C_row (current row of C)
    movq    %rbx, %r9           // %r9 = A_row (current row of A)

    // Outer loop over i (rows of C and A)
    xorq    %rax, %rax          // %rax = i = 0
.loop_i:
    cmpq    %r12, %rax
    jge     .end_i

    // --- Scale C[i][:] by beta ---
    movq    %r13, %rsi          // %rsi = nj
    shrq    $2, %rsi            // %rsi = nj / 4 (vector iterations)
    xorq    %rdx, %rdx          // %rdx = j (element index)
    testq   %rsi, %rsi
    jz      .scale_remainder

.scale_vector:
    vmovupd (%r8,%rdx,8), %ymm2     // Load C[i][j:j+3]
    vmulpd  %ymm1, %ymm2, %ymm2     // Multiply by beta
    vmovupd %ymm2, (%r8,%rdx,8)     // Store back
    addq    $4, %rdx
    decq    %rsi
    jnz     .scale_vector

.scale_remainder:
    movq    %r13, %rsi
    andq    $3, %rsi                // %rsi = nj % 4
    jz      .scale_done
.scale_scalar:
    movsd   (%r8,%rdx,8), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, (%r8,%rdx,8)
    incq    %rdx
    decq    %rsi
    jnz     .scale_scalar
.scale_done:

    // --- Loop over k (columns of A / rows of B) ---
    xorq    %rcx, %rcx          // %rcx = k = 0
    movq    %rbp, %rdi          // %rdi = B_row (current row of B)

.loop_k:
    cmpq    %r14, %rcx
    jge     .end_k

    // Load A[i][k] and compute alpha * A[i][k]
    vmovsd  (%r9,%rcx,8), %xmm5     // Load scalar A[i][k]
    vbroadcastsd %xmm5, %ymm5       // Broadcast to 4 lanes
    vmulpd  %ymm0, %ymm5, %ymm2     // %ymm2 = alpha * A[i][k] (4 copies)

    // --- Inner loop over j (columns of C and B) ---
    xorq    %rdx, %rdx          // %rdx = j = 0
    movq    %r13, %rsi          // %rsi = nj
    shrq    $2, %rsi            // %rsi = nj / 4
    testq   %rsi, %rsi
    jz      .k_remainder

.k_vector:
    vmovupd (%r8,%rdx,8), %ymm3     // Load C[i][j:j+3]
    vmovupd (%rdi,%rdx,8), %ymm4    // Load B[k][j:j+3]
    vfmadd231pd %ymm2, %ymm4, %ymm3 // C += (alpha*A_ik) * B
    vmovupd %ymm3, (%r8,%rdx,8)     // Store C[i][j:j+3]
    addq    $4, %rdx
    decq    %rsi
    jnz     .k_vector

.k_remainder:
    movq    %r13, %rsi
    andq    $3, %rsi                // %rsi = nj % 4
    jz      .k_done
.k_scalar:
    movsd   (%r8,%rdx,8), %xmm3     // Load C[i][j]
    movsd   (%rdi,%rdx,8), %xmm4    // Load B[k][j]
    vfmadd231sd %xmm2, %xmm4, %xmm3 // C += alpha*A_ik * B (scalar)
    movsd   %xmm3, (%r8,%rdx,8)     // Store C[i][j]
    incq    %rdx
    decq    %rsi
    jnz     .k_scalar

.k_done:
    incq    %rcx                    // k++
    addq    %r10, %rdi              // B_row += nj8 (next row of B)
    jmp     .loop_k

.end_k:

    // Advance to next row i
    incq    %rax                    // i++
    addq    %r10, %r8               // C_row += nj8
    addq    %r11, %r9               // A_row += nk8
    jmp     .loop_i

.end_i:

    // Epilogue: restore registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemm, .-gemm
