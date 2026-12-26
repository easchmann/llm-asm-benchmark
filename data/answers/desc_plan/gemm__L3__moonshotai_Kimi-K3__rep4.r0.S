/* gemm.S
 *
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * Computes C = alpha*(A*B) + beta*C, all matrices row-major doubles.
 *
 * System V AMD64 argument mapping:
 *   rdi = ni, rsi = nj, rdx = nk
 *   xmm0 = alpha, xmm1 = beta
 *   rcx = C, r8 = A, r9 = B
 *
 * Strategy:
 *   Phase 1: flat loop over N = ni*nj elements, C[j] *= beta.
 *   Phase 2: for i, for k, for j:
 *              C[i][j] += (alpha * A[i][k]) * B[k][j]
 *            vectorized over j (4-wide AVX, then 2-wide, then scalar).
 *
 * Uses AVX/FMA (VEX), no calls, all memory accesses unaligned-safe.
 */

    .text
    .globl  gemm
    .type   gemm, @function
gemm:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* ------------------------------------------------------------------
     * Phase 1: C[j] *= beta for j in [0, ni*nj)
     * rax = N = ni*nj, r10 = j, ymm1 = beta broadcast (lane0 = beta)
     * ------------------------------------------------------------------ */
    mov     %rdi, %rax
    imul    %rsi, %rax              /* rax = N = ni*nj */
    vbroadcastsd %xmm1, %ymm1       /* ymm1 = {beta,beta,beta,beta} */
    xor     %r10d, %r10d            /* j = 0 */

.Lp1_vec:
    lea     4(%r10), %r11
    cmp     %rax, %r11              /* j+4 > N ? */
    jg      .Lp1_tail2
    vmovupd (%rcx,%r10,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx,%r10,8)
    add     $4, %r10
    jmp     .Lp1_vec

.Lp1_tail2:
    lea     2(%r10), %r11
    cmp     %rax, %r11              /* j+2 > N ? */
    jg      .Lp1_tail1
    vmovupd (%rcx,%r10,8), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm2     /* 2 doubles */
    vmovupd %xmm2, (%rcx,%r10,8)
    add     $2, %r10

.Lp1_tail1:
    cmp     %rax, %r10              /* j >= N ? */
    jge     .Lp1_done
    vmovsd  (%rcx,%r10,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2     /* 1 double */
    vmovsd  %xmm2, (%rcx,%r10,8)

.Lp1_done:

    /* ------------------------------------------------------------------
     * Phase 2: C[i][j] += (alpha*A[i][k]) * B[k][j]
     *   rbx = i, r12 = k, r10 = j
     *   r13 = cRow = C + i*nj*8 (running)
     *   r14 = bRow = B + k*nj*8 (reset per i)
     *   r15 = aRow = A + i*nk*8 (running)
     *   ymm2 = broadcast(alpha*A[i][k]); low xmm/scalar lanes valid too
     * ------------------------------------------------------------------ */
    xor     %ebx, %ebx              /* i = 0 */
    mov     %rcx, %r13              /* cRow = C */
    mov     %r8,  %r15              /* aRow = A */

.Li_loop:
    cmp     %rdi, %rbx
    jge     .Ldone
    mov     %r9, %r14               /* bRow = B */
    xor     %r12d, %r12d            /* k = 0 */

.Lk_loop:
    cmp     %rdx, %r12
    jge     .Lk_done

    /* a = alpha * A[i][k], broadcast to all 4 lanes */
    vmovsd  (%r15,%r12,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    xor     %r10d, %r10d            /* j = 0 */

.Lj_vec:
    lea     4(%r10), %r11
    cmp     %rsi, %r11              /* j+4 > nj ? */
    jg      .Lj_tail2
    vmovupd (%r14,%r10,8), %ymm3    /* B[k][j..j+3] */
    vmovupd (%r13,%r10,8), %ymm4    /* C[i][j..j+3] */
    vfmadd231pd %ymm3, %ymm2, %ymm4 /* C += a*B */
    vmovupd %ymm4, (%r13,%r10,8)
    add     $4, %r10
    jmp     .Lj_vec

.Lj_tail2:
    lea     2(%r10), %r11
    cmp     %rsi, %r11              /* j+2 > nj ? */
    jg      .Lj_tail1
    vmovupd (%r14,%r10,8), %xmm3
    vmovupd (%r13,%r10,8), %xmm4
    vfmadd231pd %xmm3, %xmm2, %xmm4 /* 2 doubles */
    vmovupd %xmm4, (%r13,%r10,8)
    add     $2, %r10

.Lj_tail1:
    cmp     %rsi, %r10              /* j >= nj ? */
    jge     .Lj_done
    vmovsd  (%r14,%r10,8), %xmm3
    vmovsd  (%r13,%r10,8), %xmm4
    vfmadd231sd %xmm3, %xmm2, %xmm4 /* 1 double */
    vmovsd  %xmm4, (%r13,%r10,8)

.Lj_done:
    lea     (%r14,%rsi,8), %r14     /* bRow += nj*8 */
    inc     %r12
    jmp     .Lk_loop

.Lk_done:
    lea     (%r13,%rsi,8), %r13     /* cRow += nj*8 */
    lea     (%r15,%rdx,8), %r15     /* aRow += nk*8 */
    inc     %rbx
    jmp     .Li_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
