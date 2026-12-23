/*
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * A: ni x nk, B: nk x nj, C: ni x nj, all row-major.
 * C = beta*C + alpha * A * B, with C updated in place row by row.
 *
 * System V AMD64 calling convention:
 *   ni   -> rdi      nj  -> rsi     nk  -> rdx
 *   alpha-> xmm0    beta-> xmm1
 *   C    -> rcx     A   -> r8      B   -> r9
 *
 * Uses AVX (4 doubles per vector) with scalar tails.
 *
 * Pointer usage:
 *   r11 = rows of C left (i counter)
 *   r12 = k counter
 *   r13 -> current A element A[i][k]; after the k-loop it has already
 *          advanced to A[i+1][0] (no extra row advance needed).
 *   rbp -> current B row start/element B[k][j]; after each row of B it
 *          has already advanced to B[k+1][0].
 *   r15 -> C[i][0]
 */
    .text
    .globl  gemm
    .type   gemm, @function
gemm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r15

    vbroadcastsd %xmm0, %ymm12        /* ymm12 = alpha (all lanes) */
    vbroadcastsd %xmm1, %ymm13        /* ymm13 = beta  (all lanes) */

    mov     %rdi, %r11                /* r11 = i counter = ni */
    mov     %r8,  %r13                /* r13 -> A[i][0]       */
    mov     %rcx, %r15                /* r15 -> C[i][0]       */

.Li_loop:
    /* ---- scale row i of C by beta:  C[i][j] *= beta ---- */
    mov     %rsi, %rax                /* rax = nj (elements remaining) */
    mov     %r15, %rbx                /* rbx -> C[i][0]                */
    cmp     $4,  %rax
    jb      .Lbeta_tail
.Lbeta_vec:
    vmulpd  (%rbx), %ymm13, %ymm0
    vmovupd %ymm0, (%rbx)
    add     $32, %rbx
    sub     $4,  %rax
    cmp     $4,  %rax
    jae     .Lbeta_vec
.Lbeta_tail:
    test    %rax, %rax
    je      .Lbeta_done
    vmulsd  (%rbx), %xmm13, %xmm0
    vmovsd  %xmm0, (%rbx)
    add     $8,  %rbx
    dec     %rax
    jnz     .Lbeta_tail
.Lbeta_done:

    /* ---- k loop: C[i][j] += alpha*A[i][k]*B[k][j] ---- */
    mov     %rdx, %r12                /* r12 = k counter = nk */
    mov     %r9,  %rbp                /* rbp -> B[k][0]       */
.Lk_loop:
    /* a_scalar = alpha * A[i][k], broadcast to all lanes */
    vmulsd  (%r13), %xmm12, %xmm2
    vbroadcastsd %xmm2, %ymm2

    /* inner j loop over the row */
    mov     %rsi, %rax                /* rax = nj (elements remaining) */
    mov     %r15, %rbx                /* rbx -> C[i][j]                */
    cmp     $4,  %rax
    jb      .Lj_tail
.Lj_vec:
    vmulpd  (%rbp), %ymm2, %ymm3
    vaddpd  (%rbx), %ymm3, %ymm3
    vmovupd %ymm3, (%rbx)
    add     $32, %rbp
    add     $32, %rbx
    sub     $4,  %rax
    cmp     $4,  %rax
    jae     .Lj_vec
.Lj_tail:
    test    %rax, %rax
    je      .Lj_done
    vmulsd  (%rbp), %xmm2, %xmm3
    vaddsd  (%rbx), %xmm3, %xmm3
    vmovsd  %xmm3, (%rbx)
    add     $8,  %rbp
    add     $8,  %rbx
    dec     %rax
    jnz     .Lj_tail
.Lj_done:
    add     $8,  %r13                 /* next A[i][k]; advances nk*8 total,
                                         i.e. already at A[i+1][0] after loop */
    dec     %r12
    jnz     .Lk_loop

    /* advance to next row i; r13 already points at the next A row */
    lea     (%r15,%rsi,8), %r15       /* C row ptr  += nj*8 */
    dec     %r11
    jnz     .Li_loop

    vzeroupper
    pop     %r15
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
