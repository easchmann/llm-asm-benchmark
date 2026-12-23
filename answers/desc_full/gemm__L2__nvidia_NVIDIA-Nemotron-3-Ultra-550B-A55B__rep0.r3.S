.code64
/*
 * GEMM: C = alpha * A * B + beta * C
 * A: ni x nk (row-major), B: nk x nj (row-major), C: ni x nj (row-major)
 * AVX2 implementation (256-bit, 4 doubles per vector)
 * System V AMD64 ABI
 */
.text
.p2align 4
.globl gemm
.type gemm, @function
gemm:
    /* Save callee-saved registers */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Register assignment:
     * rdi = ni (will save to rbx)
     * rsi = nj (will save to r12)
     * rdx = nk (will save to r13)
     * rcx = C (will save to r14)
     * r8  = A (will save to r15)
     * r9  = B (keep in r9)
     * xmm0 = alpha
     * xmm1 = beta
     */
    movq %rdi, %rbx        /* rbx = ni */
    movq %rsi, %r12        /* r12 = nj */
    movq %rdx, %r13        /* r13 = nk */
    movq %rcx, %r14        /* r14 = C base */
    movq %r8,  %r15        /* r15 = A base */
    /* r9 = B base */

    /* Broadcast alpha and beta to vector registers */
    vbroadcastsd %xmm0, %ymm0   /* ymm0 = alpha (for broadcasting A*alpha) */
    vbroadcastsd %xmm1, %ymm1   /* ymm1 = beta  (for scaling C) */

    /* Precompute strides in bytes */
    leaq (,%r12,8), %r8         /* r8 = nj * 8 (B row stride, C row stride) */
    leaq (,%r13,8), %r11        /* r11 = nk * 8 (A row stride) */

    /* Vector loop limit: largest multiple of 4 <= nj */
    movq %r12, %rbp
    andq $-4, %rbp              /* rbp = nj & -4 (number of vector elements) */
    shlq $3, %rbp               /* rbp = vector_limit_bytes = (nj & -4) * 8 */

    /* Outer loop over i (rows of A and C) */
    xorq %rdi, %rdi             /* i = 0 */
    movq %r15, %rdx             /* rdx = A_row_ptr (starts at A base) */
    movq %r14, %rcx             /* rcx = C_row_ptr (starts at C base) */

.i_loop:
    /* Middle loop over j (columns of C and B) - vectorized by 4 */
    xorq %rsi, %rsi             /* j_byte = 0 */
.j_vec_loop:
    cmpq %rbp, %rsi
    jge .j_vec_done

    /* Load C[i][j:j+4] and multiply by beta */
    vmovupd (%rcx, %rsi), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2  /* ymm2 = beta * C[i][j:j+4] */

    /* Inner loop over k */
    movq %rdx, %r10             /* r10 = A_ptr = A_row_ptr */
    leaq (%r9, %rsi), %rax      /* rax = B_ptr = B_base + j_byte */
    xorq %rbp, %rbp             /* k = 0 */

.k_loop:
    cmpq %r13, %rbp
    jge .k_done

    /* Load A[i][k], multiply by alpha, broadcast to vector */
    vmovsd (%r10), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3  /* xmm3 = alpha * A[i][k] */
    vbroadcastsd %xmm3, %ymm3   /* ymm3 = [alpha*A[i][k]] x 4 */

    /* Load B[k][j:j+4] */
    vmovupd (%rax), %ymm4

    /* ymm2 += ymm3 * ymm4 */
    vmulpd %ymm3, %ymm4, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2

    /* Next k */
    addq $8, %r10               /* A_ptr += 8 */
    addq %r8, %rax              /* B_ptr += nj*8 (next row of B) */
    incq %rbp
    jmp .k_loop

.k_done:
    /* Store result to C[i][j:j+4] */
    vmovupd %ymm2, (%rcx, %rsi)

    /* Next j chunk (4 elements = 32 bytes) */
    addq $32, %rsi
    jmp .j_vec_loop

.j_vec_done:
    /* Remainder loop for j not multiple of 4 (scalar) */
    /* j_index = vector_limit_bytes / 8 = nj & -4 */
    movq %rbp, %rsi
    shrq $3, %rsi               /* rsi = j_index (first remainder column) */
    cmpq %r12, %rsi
    jge .rem_done

.rem_loop:
    /* Load C[i][j] * beta */
    vmovsd (%rcx, %rsi, 8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2  /* xmm2 = beta * C[i][j] */

    /* Inner product over k */
    movq %rdx, %r10             /* r10 = A_ptr = A_row_ptr */
    leaq (%r9, %rsi, 8), %rax   /* rax = B_ptr = B_base + j*8 */
    xorq %rbp, %rbp             /* k = 0 */

.rem_k_loop:
    cmpq %r13, %rbp
    jge .rem_k_done

    vmovsd (%r10), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3  /* xmm3 = alpha * A[i][k] */
    vmulsd (%rax), %xmm3, %xmm3 /* xmm3 *= B[k][j] */
    vaddsd %xmm3, %xmm2, %xmm2  /* accumulate */

    addq $8, %r10               /* A_ptr += 8 */
    addq %r8, %rax              /* B_ptr += nj*8 */
    incq %rbp
    jmp .rem_k_loop

.rem_k_done:
    vmovsd %xmm2, (%rcx, %rsi, 8)

    incq %rsi
    cmpq %r12, %rsi
    jl .rem_loop

.rem_done:
    /* Advance to next row i */
    addq %r11, %rdx             /* A_row_ptr += nk*8 */
    addq %r8, %rcx              /* C_row_ptr += nj*8 */
    incq %rdi
    cmpq %rbx, %rdi
    jne .i_loop

    /* Restore callee-saved registers and return */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size gemm, .-gemm
