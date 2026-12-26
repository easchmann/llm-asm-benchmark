/* gemm.S - AVX2 implementation of GEMM: C = beta*C + alpha*A*B */
/* Matrix dimensions: A (ni x nk), B (nk x nj), C (ni x nj), row-major */

    .text
    .globl gemm
    .type gemm, @function
gemm:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments (System V AMD64 ABI):
       rdi = ni, rsi = nj, rdx = nk
       xmm0 = alpha, xmm1 = beta
       rcx = C, r8 = A, r9 = B
    */
    movq    %rdi, %rbx        /* rbx = ni */
    movq    %rsi, %r12        /* r12 = nj */
    movq    %rdx, %r13        /* r13 = nk */
    movq    %rcx, %r14        /* r14 = C base */
    movq    %r8,  %r15        /* r15 = A base */
    /* r9 = B base (keep in r9) */

    /* Broadcast alpha and beta to YMM registers for vector operations */
    vbroadcastsd    %xmm0, %ymm0    /* ymm0 = alpha */
    vbroadcastsd    %xmm1, %ymm1    /* ymm1 = beta */

    /* Outer loop over i (rows of A and C) */
    xorq    %r11, %r11        /* r11 = i = 0 */
.loop_i:
    cmpq    %r11, %rbx
    jge     .end_i

    /* Compute C_row = C + i * nj * 8 */
    movq    %r14, %rsi        /* rsi = C base */
    movq    %r11, %rax
    imulq   %r12, %rax        /* rax = i * nj */
    salq    $3, %rax          /* rax = i * nj * 8 */
    addq    %rax, %rsi        /* rsi = C_row */

    /* Compute A_row = A + i * nk * 8 */
    movq    %r15, %rdi        /* rdi = A base */
    movq    %r11, %rax
    imulq   %r13, %rax        /* rax = i * nk */
    salq    $3, %rax          /* rax = i * nk * 8 */
    addq    %rax, %rdi        /* rdi = A_row */

    /* B_ptr starts at B base for each i */
    movq    %r9, %r10         /* r10 = B_ptr */

    /* --- Scale row i of C by beta --- */
    xorq    %rcx, %rcx        /* rcx = j = 0 */
.beta_loop:
    cmpq    %rcx, %r12
    jge     .beta_done

    leaq    4(%rcx), %rax
    cmpq    %rax, %r12
    jg      .beta_scalar

    /* Vectorized beta scaling (4 doubles) */
    vmovupd (%rsi,%rcx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rcx,8)
    addq    $4, %rcx
    jmp     .beta_loop

.beta_scalar:
    /* Scalar beta scaling for remainder (1-3 elements) */
    vmovsd  (%rsi,%rcx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%rcx,8)
    incq    %rcx
    cmpq    %rcx, %r12
    jl      .beta_scalar

.beta_done:

    /* --- Accumulate A * B --- */
    /* A_element_ptr walks along A_row */
    movq    %rdi, %rdx        /* rdx = A_element_ptr */

    xorq    %r8, %r8          /* r8 = k = 0 */
.loop_k:
    cmpq    %r8, %r13
    jge     .end_k

    /* Load A[i][k], multiply by alpha, broadcast to ymm2 */
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2       /* xmm2 = alpha * A[i][k] */
    vbroadcastsd %xmm2, %ymm2         /* ymm2 = [alpha*A, alpha*A, alpha*A, alpha*A] */

    /* Inner loop over j (columns of B and C) */
    xorq    %rcx, %rcx        /* rcx = j = 0 */
.loop_j:
    cmpq    %rcx, %r12
    jge     .end_j

    leaq    4(%rcx), %rax
    cmpq    %rax, %r12
    jg      .loop_j_scalar

    /* Vectorized FMA: C += alpha*A*B */
    vmovupd (%r10,%rcx,8), %ymm3      /* load B[k][j..j+3] */
    vmovupd (%rsi,%rcx,8), %ymm4      /* load C[i][j..j+3] */
    vfmadd231pd %ymm2, %ymm3, %ymm4   /* ymm4 = ymm2 * ymm3 + ymm4 */
    vmovupd %ymm4, (%rsi,%rcx,8)      /* store C[i][j..j+3] */
    addq    $4, %rcx
    jmp     .loop_j

.loop_j_scalar:
    /* Scalar FMA for remainder */
    vmovsd  (%r10,%rcx,8), %xmm3
    vmovsd  (%rsi,%rcx,8), %xmm4
    vfmadd231sd %xmm2, %xmm3, %xmm4   /* xmm4 = xmm2 * xmm3 + xmm4 */
    vmovsd  %xmm4, (%rsi,%rcx,8)
    incq    %rcx
    cmpq    %rcx, %r12
    jl      .loop_j_scalar

.end_j:
    /* Advance pointers for next k */
    addq    $8, %rdx                  /* next A element */
    leaq    (%r10,%r12,8), %r10       /* B_ptr += nj * 8 (next row of B) */
    incq    %r8
    jmp     .loop_k

.end_k:
    incq    %r11
    jmp     .loop_i

.end_i:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size gemm, .-gemm
