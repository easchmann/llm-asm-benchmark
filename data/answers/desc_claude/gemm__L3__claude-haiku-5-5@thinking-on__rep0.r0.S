/* C = alpha * A * B + beta * C
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * Arguments (System V):
 *   rdi = ni, rsi = nj, rdx = nk
 *   xmm0 = alpha, xmm1 = beta
 *   rcx = C, r8 = A, r9 = B
 *
 * Uses SSE2 only. Vectorizes the inner j loop two doubles at a time.
 */

    .text
    .globl gemm
    .type  gemm, @function

gemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Step 1: C[idx] *= beta for all ni*nj elements */
    movq    %rdi, %rax
    imulq   %rsi, %rax              /* rax = ni*nj */
    xorq    %r10, %r10
.Lscale:
    cmpq    %rax, %r10
    jge     .Lscale_done
    movsd   (%rcx,%r10,8), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, (%rcx,%r10,8)
    incq    %r10
    jmp     .Lscale
.Lscale_done:

    /* Step 2: C[i][j] += alpha * A[i][k] * B[k][j] */
    xorq    %r10, %r10              /* i = 0 */
.Li:
    cmpq    %rdi, %r10
    jge     .Ldone

    movq    %r10, %r13
    imulq   %rsi, %r13              /* i*nj */
    leaq    (%rcx,%r13,8), %r14     /* r14 = &C[i][0] */

    movq    %r10, %r13
    imulq   %rdx, %r13              /* i*nk */
    leaq    (%r8,%r13,8), %r15      /* r15 = &A[i][0] */

    xorq    %r11, %r11              /* k = 0 */
.Lk:
    cmpq    %rdx, %r11
    jge     .Lk_done

    movsd   (%r15,%r11,8), %xmm2    /* A[i][k] */
    mulsd   %xmm0, %xmm2            /* a = alpha * A[i][k] */
    unpcklpd %xmm2, %xmm2           /* broadcast a to both lanes */

    movq    %r11, %r13
    imulq   %rsi, %r13              /* k*nj */
    leaq    (%r9,%r13,8), %rbx      /* rbx = &B[k][0] */

    xorq    %r12, %r12              /* j = 0 */

    /* Packed loop: two columns at a time */
.Lj2:
    leaq    2(%r12), %rax
    cmpq    %rsi, %rax
    jg      .Lj_tail
    movupd  (%rbx,%r12,8), %xmm3    /* B[k][j..j+1] */
    mulpd   %xmm2, %xmm3            /* a * B */
    movupd  (%r14,%r12,8), %xmm4    /* C[i][j..j+1] */
    addpd   %xmm3, %xmm4
    movupd  %xmm4, (%r14,%r12,8)
    addq    $2, %r12
    jmp     .Lj2

    /* Scalar tail for the last column when nj is odd */
.Lj_tail:
    cmpq    %rsi, %r12
    jge     .Lk_next
    movsd   (%rbx,%r12,8), %xmm3
    mulsd   %xmm2, %xmm3            /* low lane of xmm2 holds a */
    addsd   (%r14,%r12,8), %xmm3
    movsd   %xmm3, (%r14,%r12,8)
    incq    %r12
    jmp     .Lj_tail

.Lk_next:
    incq    %r11
    jmp     .Lk
.Lk_done:
    incq    %r10
    jmp     .Li

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
