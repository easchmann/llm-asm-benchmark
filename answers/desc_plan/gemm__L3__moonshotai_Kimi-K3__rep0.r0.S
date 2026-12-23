/* void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * System V AMD64 arguments:
 *   %rdi = ni, %rsi = nj, %rdx = nk
 *   %xmm0 = alpha, %xmm1 = beta
 *   %rcx = C, %r8 = A, %r9 = B
 *
 * Computes, for all i in [0,ni), j in [0,nj):
 *   C[i][j] = alpha * sum_k(A[i][k] * B[k][j]) + beta * C[i][j]
 * Row-major, 8-byte doubles. 4-wide AVX main loop, scalar tail.
 *
 * Register map inside the function:
 *   %r12 = 8*nj            (row stride of B and C in bytes)
 *   %r13 = 8*nk            (row stride of A in bytes)
 *   %rbp = (nj>>2)<<5      (bytes per row covered by full 4-double blocks)
 *   %r10 = i               (outer loop index)
 *   %r11 = byte offset within current row (vector part then tail)
 *   %rbx = k               (inner loop index)
 *   %r14 = &A[i][0]        (advanced by %r13 per row)
 *   %r15 = &C[i][0]        (advanced by %r12 per row)
 *   %rax = running pointer into B (advances by %r12 per k)
 *   %xmm0/%xmm1 = scalar alpha/beta (never written)
 *   %ymm4/%ymm5 = broadcast alpha/beta
 *   %ymm6 = vector accumulator, %ymm7 = A broadcast, %ymm8 = B, %ymm9 = C
 *   %xmm2 = scalar accumulator, %xmm3 = scalar scratch
 */
    .text
    .globl  gemm
    .type   gemm, @function
gemm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* byte strides and vector-block bound */
    movq    %rsi, %r12
    shlq    $3, %r12            /* r12 = 8*nj            */
    movq    %rdx, %r13
    shlq    $3, %r13            /* r13 = 8*nk            */
    movq    %rsi, %rbp
    shrq    $2, %rbp
    shlq    $5, %rbp            /* rbp = (nj/4)*32       */

    movq    %r8, %r14           /* current A row         */
    movq    %rcx, %r15          /* current C row         */
    xorq    %r10, %r10          /* i = 0                 */

    vbroadcastsd %xmm0, %ymm4   /* alpha splatted (AVX2) */
    vbroadcastsd %xmm1, %ymm5   /* beta  splatted (AVX2) */

.L_i_test:
    cmpq    %rdi, %r10
    jge     .L_done
    xorq    %r11, %r11          /* offset within row = 0 */

/* ---- vector part: columns [r11, r11+4) while r11 < rbp ---- */
.L_vec_test:
    cmpq    %rbp, %r11
    jge     .L_tail_test

    vxorpd  %ymm6, %ymm6, %ymm6 /* acc = 0               */
    movq    %r9, %rax
    addq    %r11, %rax          /* rax = &B[0][j..]      */
    xorq    %rbx, %rbx          /* k = 0                 */

.L_kvec_test:
    cmpq    %rdx, %rbx
    jge     .L_kvec_done

    vbroadcastsd (%r14,%rbx,8), %ymm7   /* A[i][k] x4      */
    vmovupd (%rax), %ymm8               /* B[k][j..j+3]    */
    vmulpd  %ymm7, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm6, %ymm6         /* acc += A*B      */
    addq    %r12, %rax                  /* next B row      */
    incq    %rbx
    jmp     .L_kvec_test

.L_kvec_done:
    vmulpd  %ymm4, %ymm6, %ymm6         /* alpha * sum     */
    vmovupd (%r15,%r11), %ymm9          /* C[i][j..j+3]    */
    vmulpd  %ymm5, %ymm9, %ymm9         /* beta * C        */
    vaddpd  %ymm9, %ymm6, %ymm6
    vmovupd %ymm6, (%r15,%r11)          /* store 4 doubles */

    addq    $32, %r11
    jmp     .L_vec_test

/* ---- scalar tail: remaining nj % 4 columns (whole row if nj < 4) ---- */
.L_tail_test:
    cmpq    %r12, %r11
    jge     .L_row_end

    vxorpd  %xmm2, %xmm2, %xmm2 /* acc = 0               */
    movq    %r9, %rax
    addq    %r11, %rax          /* rax = &B[0][j]        */
    xorq    %rbx, %rbx          /* k = 0                 */

.L_kscal_test:
    cmpq    %rdx, %rbx
    jge     .L_kscal_done

    vmovsd  (%r14,%rbx,8), %xmm3        /* A[i][k]         */
    vmulsd  (%rax), %xmm3, %xmm3        /* * B[k][j]       */
    vaddsd  %xmm3, %xmm2, %xmm2         /* acc += product  */
    addq    %r12, %rax                  /* next B row      */
    incq    %rbx
    jmp     .L_kscal_test

.L_kscal_done:
    vmulsd  %xmm0, %xmm2, %xmm2         /* alpha * sum     */
    vmovsd  (%r15,%r11), %xmm3          /* C[i][j]         */
    vmulsd  %xmm1, %xmm3, %xmm3         /* beta * C        */
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r15,%r11)          /* store 1 double  */

    addq    $8, %r11
    jmp     .L_tail_test

.L_row_end:
    addq    %r13, %r14          /* next A row */
    addq    %r12, %r15          /* next C row */
    incq    %r10
    jmp     .L_i_test

.L_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
