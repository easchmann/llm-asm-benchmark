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
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15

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

    mov rbx, rdi        /* ni */
    mov r12, rsi        /* nj */
    mov r13, rdx        /* nk */
    mov r14, rcx        /* C */
    mov r15, r8         /* A */
    /* r9 = B */

    /* Precompute constants */
    lea r8, [r12*8]     /* r8 = nj_bytes (stride of B rows) */

    /* vector_limit_bytes = (nj & -4) * 8 */
    mov rbp, r12
    and rbp, -4
    shl rbp, 3          /* rbp = vector_limit_bytes (multiple of 32) */

    /* Broadcast beta to ymm0 for vector scaling */
    vbroadcastsd ymm0, xmm1   /* ymm0 = beta */
    /* alpha remains in xmm0 (scalar) */

    /* Initialize row pointers for i = 0 */
    mov rsi, r15        /* A_row = A_base */
    mov rcx, r14        /* C_row = C_base */

    /* Outer loop over i (rows of A and C) */
    xor rdi, rdi        /* i = 0 */
.i_loop:
    /* Vectorized loop over j (columns of C and B) by 4 doubles (32 bytes) */
    xor rdx, rdx        /* j_byte = 0 */
.j_vec_loop:
    cmp rdx, rbp
    jge .j_vec_done

    /* Load C[i][j:j+4] and scale by beta */
    vmovupd ymm2, [rcx + rdx]
    vmulpd ymm2, ymm2, ymm0

    /* Pointers for inner product over k */
    mov r11, rsi                /* A_ptr = A_row */
    lea r10, [r9 + rdx]         /* B_ptr = B_base + j_byte */

    /* Inner loop over k */
    xor rax, rax                /* k = 0 */
.k_loop:
    cmp rax, r13
    jge .k_done

    /* Load A[i][k], multiply by alpha, broadcast to ymm4 */
    vmovsd xmm5, [r11]
    vmulsd xmm5, xmm5, xmm0     /* xmm0 = alpha */
    vbroadcastsd ymm4, xmm5

    /* Load B[k][j:j+4] */
    vmovupd ymm3, [r10]

    /* ymm2 += ymm4 * ymm3 */
    vmulpd ymm3, ymm4, ymm3
    vaddpd ymm2, ymm2, ymm3

    /* Advance pointers */
    add r11, 8
    add r10, r8
    inc rax
    jmp .k_loop
.k_done:

    /* Store result */
    vmovupd [rcx + rdx], ymm2

    /* Next j chunk */
    add rdx, 32
    jmp .j_vec_loop
.j_vec_done:

    /* Remainder loop for j not multiple of 4 (scalar) */
    /* rax = first remainder element index = vector_limit_bytes / 8 */
    mov rax, rbp
    shr rax, 3
    cmp rax, r12
    jge .rem_done

.rem_loop:
    /* Load C[i][j] * beta */
    vmovsd xmm5, [rcx + rax*8]
    vmulsd xmm5, xmm5, xmm1     /* xmm1 = beta */

    /* Inner product over k */
    xor rdx, rdx                /* k = 0 */
    mov r11, rsi                /* A_ptr = A_row */
    lea r10, [r9 + rax*8]       /* B_ptr = B_base + j*8 */

.rem_k_loop:
    cmp rdx, r13
    jge .rem_k_done

    vmovsd xmm4, [r11]
    vmulsd xmm4, xmm4, xmm0     /* xmm0 = alpha */
    vmulsd xmm4, xmm4, [r10]    /* xmm4 = alpha * A[i][k] * B[k][j] */
    vaddsd xmm5, xmm5, xmm4

    add r11, 8
    add r10, r8
    inc rdx
    jmp .rem_k_loop
.rem_k_done:

    vmovsd [rcx + rax*8], xmm5

    inc rax
    cmp rax, r12
    jl .rem_loop
.rem_done:

    /* Advance to next row */
    lea rsi, [rsi + r13*8]   /* A_row += nk * 8 */
    lea rcx, [rcx + r12*8]   /* C_row += nj * 8 */
    inc rdi
    cmp rdi, rbx
    jne .i_loop

    /* Restore callee-saved registers and return */
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

.size gemm, .-gemm
