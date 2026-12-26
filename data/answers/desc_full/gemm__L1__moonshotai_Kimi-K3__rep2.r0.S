/* gemm: void gemm(long ni, long nj, long nk, double alpha, double beta,
 *                  double *C, const double *A, const double *B)
 *
 * System V ABI:
 *   rdi = ni, rsi = nj, rdx = nk
 *   xmm0 = alpha, xmm1 = beta
 *   rcx = C, r8 = A, r9 = B
 *
 * Uses AVX2 (4-wide double vectors). Row-major layout.
 */
    .text
    .globl  gemm
    .type   gemm, @function
gemm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    vbroadcastsd %xmm1, %ymm1     /* ymm1 = {beta,beta,beta,beta} (low lane still beta) */

    mov     %rsi, %r12
    shl     $3, %r12              /* r12 = nj*8  (row stride of B and C, bytes) */
    lea     -32(%r12), %r14       /* r14 = bound for 4-wide vector loops */
    mov     %rdx, %r13
    shl     $3, %r13              /* r13 = nk*8  (row stride of A, bytes) */

    mov     %rcx, %rbp            /* rbp = &C[i][0] */
    /* r8 already = &A[i][0] */
    xor     %ebx, %ebx            /* rbx = i */

.Louter:
    cmp     %rdi, %rbx
    jge     .Lret

    /* ---- C[i][:] = beta * C[i][:] ---- */
    xor     %r10, %r10            /* r10 = j byte offset */
.Lbeta_vec:
    cmp     %r14, %r10            /* while offset <= nj*8-32 */
    jg      .Lbeta_tail
    vmovupd (%rbp,%r10), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rbp,%r10)
    add     $32, %r10
    jmp     .Lbeta_vec
.Lbeta_tail:
    cmp     %r12, %r10
    jge     .Lbeta_done
    vmovsd  (%rbp,%r10), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbp,%r10)
    add     $8, %r10
    jmp     .Lbeta_tail
.Lbeta_done:

    /* ---- for k: C[i][:] += (alpha*A[i][k]) * B[k][:] ---- */
    xor     %r11, %r11            /* r11 = k */
.Lk_loop:
    cmp     %rdx, %r11
    jge     .Lk_done

    vmovsd  (%r8,%r11,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2   /* a = alpha * A[i][k] */
    vbroadcastsd %xmm2, %ymm2     /* ymm2 = {a,a,a,a} */

    mov     %r11, %rax
    imul    %r12, %rax            /* rax = k * nj*8 */
    lea     (%r9,%rax), %r15      /* r15 = &B[k][0] */

    xor     %r10, %r10            /* r10 = j byte offset */
.Lj_vec:
    cmp     %r14, %r10
    jg      .Lj_tail
    vmovupd (%r15,%r10), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  (%rbp,%r10), %ymm3, %ymm3
    vmovupd %ymm3, (%rbp,%r10)
    add     $32, %r10
    jmp     .Lj_vec
.Lj_tail:
    cmp     %r12, %r10
    jge     .Lj_done
    vmovsd  (%r15,%r10), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%rbp,%r10), %xmm3, %xmm3
    vmovsd  %xmm3, (%rbp,%r10)
    add     $8, %r10
    jmp     .Lj_tail
.Lj_done:
    inc     %r11
    jmp     .Lk_loop
.Lk_done:

    add     %r13, %r8             /* A row pointer += nk doubles */
    add     %r12, %rbp            /* C row pointer += nj doubles */
    inc     %rbx
    jmp     .Louter

.Lret:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
