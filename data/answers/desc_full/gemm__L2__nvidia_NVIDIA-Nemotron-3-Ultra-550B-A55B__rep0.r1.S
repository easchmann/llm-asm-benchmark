.code64
/* 
 * GEMM implementation: C = alpha * A * B + beta * C
 * A: ni x nk (row-major), B: nk x nj (row-major), C: ni x nj (row-major)
 * Uses AVX2 (256-bit) for vectorization. No AVX-512, no FMA (using separate mul/add).
 * System V AMD64 ABI.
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

    /* 
     * Register assignment (after saving):
     * rbx  = ni (loop bound)
     * r12  = nj (elements per row of C and B)
     * r13  = nk (elements per row of A, columns of B)
     * r14  = C base pointer
     * r15  = A base pointer
     * r9   = B base pointer (already in r9)
     * xmm0 = alpha (scalar)
     * xmm1 = beta  (scalar)
     */

    movq %rdi, %rbx        /* ni */
    movq %rsi, %r12        /* nj */
    movq %rdx, %r13        /* nk */
    movq %rcx, %r14        /* C */
    movq %r8,  %r15        /* A */
    /* r9 = B */

    /* Precompute constants */
    leaq (%r12, %r12, 7), %r8     /* r8 = nj * 8 (stride of B rows in bytes) */

    /* vector_limit_bytes = (nj & -4) * 8 */
    movq %r12, %rbp
    andq $-4, %rbp
    shlq $3, %rbp          /* rbp = vector_limit_bytes (multiple of 32) */

    /* Broadcast beta to ymm0 for vector scaling */
    vbroadcastsd %xmm1, %ymm0   /* ymm0 = beta */
    /* alpha remains in xmm0 (scalar) */

    /* Initialize row pointers for i = 0 */
    movq %r15, %rsi        /* A_row = A_base */
    movq %r14, %rcx        /* C_row = C_base */

    /* Outer loop over i (rows of A and C) */
    xorq %rdi, %rdi        /* i = 0 */
.i_loop:
    /* Vectorized loop over j (columns of C and B) by 4 doubles (32 bytes) */
    xorq %rdx, %rdx        /* j_byte = 0 */
.j_vec_loop:
    cmpq %rbp, %rdx
    jge .j_vec_done

    /* Load C[i][j:j+4] and scale by beta */
    vmovupd (%rcx, %rdx), %ymm2
    vmulpd %ymm0, %ymm2, %ymm2

    /* Pointers for inner product over k */
    movq %rsi, %r11                /* A_ptr = A_row */
    leaq (%r9, %rdx), %r10         /* B_ptr = B_base + j_byte */

    /* Inner loop over k */
    xorq %rax, %rax                /* k = 0 */
.k_loop:
    cmpq %r13, %rax
    jge .k_done

    /* Load A[i][k], multiply by alpha, broadcast to ymm4 */
    vmovsd (%r11), %xmm5
    vmulsd %xmm0, %xmm5, %xmm5     /* xmm0 = alpha */
    vbroadcastsd %xmm5, %ymm4

    /* Load B[k][j:j+4] */
    vmovupd (%r10), %ymm3

    /* ymm2 += ymm4 * ymm3 */
    vmulpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2

    /* Advance pointers */
    addq $8, %r11
    addq %r8, %r10
    incq %rax
    jmp .k_loop
.k_done:

    /* Store result */
    vmovupd %ymm2, (%rcx, %rdx)

    /* Next j chunk */
    addq $32, %rdx
    jmp .j_vec_loop
.j_vec_done:

    /* Remainder loop for j not multiple of 4 (scalar) */
    /* rax = first remainder element index = vector_limit_bytes / 8 */
    movq %rbp, %rax
    shrq $3, %rax
    cmpq %r12, %rax
    jge .rem_done

.rem_loop:
    /* Load C[i][j] * beta */
    vmovsd (%rcx, %rax, 8), %xmm5
    vmulsd %xmm1, %xmm5, %xmm5     /* xmm1 = beta */

    /* Inner product over k */
    xorq %rdx, %rdx                /* k = 0 */
    movq %rsi, %r11                /* A_ptr = A_row */
    leaq (%r9, %rax, 8), %r10      /* B_ptr = B_base + j*8 */

.rem_k_loop:
    cmpq %r13, %rdx
    jge .rem_k_done

    vmovsd (%r11), %xmm4
    vmulsd %xmm0, %xmm4, %xmm4     /* xmm0 = alpha */
    vmulsd (%r10), %xmm4, %xmm4    /* xmm4 = alpha * A[i][k] * B[k][j] */
    vaddsd %xmm4, %xmm5, %xmm5

    addq $8, %r11
    addq %r8, %r10
    incq %rdx
    jmp .rem_k_loop
.rem_k_done:

    vmovsd %xmm5, (%rcx, %rax, 8)

    incq %rax
    cmpq %r12, %rax
    jl .rem_loop
.rem_done:

    /* Advance to next row */
    leaq (%rsi, %r13, 8), %rsi   /* A_row += nk * 8 */
    leaq (%rcx, %r12, 8), %rcx   /* C_row += nj * 8 */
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
