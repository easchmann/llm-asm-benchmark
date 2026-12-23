/* cholesky: Cholesky factorisation of a symmetric positive definite matrix.
 *
 * long cholesky(long n, double *A)
 *
 *   rdi = n, rsi = A (row-major n x n, only lower triangle is read).
 *
 * Computes lower triangular L with A = L * L^T, overwrites the lower
 * triangle of A (diagonal included) with L, returns 0 on success.
 * On failure returns k+1 where k is the first column index for which the
 * leading (k+1)x(k+1) block is not positive definite.
 *
 * System V AMD64, GNU as, AT&T syntax.  Uses SSE2/AVX only, no calls.
 */

    .text
    .globl  cholesky
    .type   cholesky, @function

cholesky:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              /* r12 = n                      */
    movq    %rsi, %r13              /* r13 = A                      */
    leaq    (,%rdi,8), %r14         /* r14 = row stride in bytes    */

    xorq    %rbx, %rbx              /* rbx = k = 0                  */

.Lk_loop:
    cmpq    %r12, %rbx
    jge     .Lsuccess               /* k == n -> done               */

    /* r15 = &A[k*n] (start of row k) */
    movq    %rbx, %rax
    imulq   %r14, %rax
    addq    %r13, %rax
    movq    %rax, %r15

    /* s = A[k][k] - sum_{j<k} L[k][j]^2 */
    vmovsd  (%r15,%rbx,8), %xmm0
    xorq    %rcx, %rcx              /* j = 0                        */
.Ldiag_sum:
    cmpq    %rbx, %rcx
    jge     .Ldiag_done
    vmovsd  (%r15,%rcx,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .Ldiag_sum
.Ldiag_done:

    /* if s <= 0.0 (or NaN): not positive definite, return k+1 */
    vxorpd  %xmm2, %xmm2, %xmm2
    vucomisd %xmm2, %xmm0
    jbe     .Lfail

    /* L[k][k] = sqrt(s); xmm0 keeps its value for later divisions */
    vsqrtsd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rbx,8)

    leaq    1(%rbx), %rbp           /* rbp = i = k+1                */
.Li_loop:
    cmpq    %r12, %rbp
    jge     .Li_done

    /* rdx = &A[i*n] (start of row i) */
    movq    %rbp, %rax
    imulq   %r14, %rax
    addq    %r13, %rax
    movq    %rax, %rdx

    /* acc = A[i][k] */
    vmovsd  (%rdx,%rbx,8), %xmm1

    /* acc -= sum_{j<k} L[i][j]*L[k][j];  4-wide AVX main loop      */
    vxorpd  %ymm4, %ymm4, %ymm4
    xorq    %rcx, %rcx              /* j = 0                        */
    movq    %rbx, %r9
    andq    $-4, %r9                /* r9 = k rounded down to mult 4 */
.Ldot4:
    cmpq    %r9, %rcx
    jge     .Ldot4_done
    vmovupd (%rdx,%rcx,8), %ymm2
    vmulpd  (%r15,%rcx,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4
    addq    $4, %rcx
    jmp     .Ldot4
.Ldot4_done:
    /* horizontal sum of ymm4, subtract from acc */
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vsubsd  %xmm4, %xmm1, %xmm1

    /* scalar remainder (j = k&~3 .. k-1) */
.Ldot_rem:
    cmpq    %rbx, %rcx
    jge     .Ldot_done
    vmovsd  (%rdx,%rcx,8), %xmm2
    vmulsd  (%r15,%rcx,8), %xmm2, %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    incq    %rcx
    jmp     .Ldot_rem
.Ldot_done:

    /* L[i][k] = acc / L[k][k] */
    vdivsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rbx,8)

    incq    %rbp
    jmp     .Li_loop
.Li_done:

    incq    %rbx
    jmp     .Lk_loop

.Lfail:
    leaq    1(%rbx), %rax           /* return k+1                   */
    jmp     .Lout
.Lsuccess:
    xorl    %eax, %eax              /* return 0                     */
.Lout:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   cholesky, .-cholesky

    .section .note.GNU-stack,"",@progbits
