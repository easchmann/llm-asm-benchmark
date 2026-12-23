/* --------------------------------------------------------------------
 * long cholesky(long n, double *A)
 *
 *   n : %rdi        A : %rsi        return value : %rax
 *
 * In-place lower-triangular Cholesky factorization of a row-major
 * n x n double matrix.  Returns 0 on success, j+1 if column j is
 * not positive definite.
 *
 * Register use (all caller-saved, no stack frame needed):
 *   %rcx = j            %r8  = &A[j*n]  (row j)
 *   %rdx = i (or k)     %r9  = &A[i*n]  (row i)
 *   %r10 = k            %rax = scratch
 *   %xmm0 = d           %xmm1 = s / scratch
 *   %xmm2 = scratch     %xmm3 = constant 0.0
 * -------------------------------------------------------------------- */
    .text
    .globl  cholesky
    .type   cholesky, @function
    .p2align 4
cholesky:
    xorpd   %xmm3, %xmm3            /* 0.0 for the d > 0 test        */
    xor     %ecx, %ecx              /* j = 0                          */

.Lloop_j:
    cmp     %rdi, %rcx
    jge     .Lret_zero              /* while (j < n)                  */

    /* r8 = &A[j*n]                                                 */
    mov     %rcx, %rax
    imul    %rdi, %rax
    lea     (%rsi,%rax,8), %r8

    /* d = A[j*n + j]                                               */
    movsd   (%r8,%rcx,8), %xmm0

    /* for (k = 0; k < j; k++) d -= A[j*n+k] * A[j*n+k];            */
    xor     %edx, %edx              /* k = 0                          */
    test    %rcx, %rcx
    jle     .Ldiag_done
    .p2align 4
.Lloop_diag_k:
    movsd   (%r8,%rdx,8), %xmm1
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    inc     %rdx
    cmp     %rcx, %rdx
    jl      .Lloop_diag_k
.Ldiag_done:

    /* if (!(d > 0.0)) return j+1;  (also catches NaN)              */
    ucomisd %xmm3, %xmm0            /* compare d against 0.0          */
    jbe     .Lfail

    sqrtsd  %xmm0, %xmm0            /* d = sqrt(d)                    */
    movsd   %xmm0, (%r8,%rcx,8)     /* A[j*n + j] = d                 */

    lea     1(%rcx), %rdx           /* i = j + 1                      */

.Lloop_i:
    cmp     %rdi, %rdx
    jge     .Lnext_j                /* while (i < n)                  */

    /* r9 = &A[i*n]                                                 */
    mov     %rdx, %rax
    imul    %rdi, %rax
    lea     (%rsi,%rax,8), %r9

    /* s = A[i*n + j]                                               */
    movsd   (%r9,%rcx,8), %xmm1

    /* for (k = 0; k < j; k++) s -= A[i*n+k] * A[j*n+k];            */
    xor     %r10d, %r10d            /* k = 0                          */
    test    %rcx, %rcx
    jle     .Lsum_done
    .p2align 4
.Lloop_s_k:
    movsd   (%r9,%r10,8), %xmm2     /* A[i*n + k]                     */
    mulsd   (%r8,%r10,8), %xmm2     /* * A[j*n + k]                   */
    subsd   %xmm2, %xmm1
    inc     %r10
    cmp     %rcx, %r10
    jl      .Lloop_s_k
.Lsum_done:

    divsd   %xmm0, %xmm1            /* s / d                          */
    movsd   %xmm1, (%r9,%rcx,8)     /* A[i*n + j] = s / d             */

    inc     %rdx
    jmp     .Lloop_i

.Lnext_j:
    inc     %rcx
    jmp     .Lloop_j

.Lfail:
    lea     1(%rcx), %rax           /* return j + 1                   */
    ret

.Lret_zero:
    xor     %eax, %eax              /* return 0                       */
    ret
    .size   cholesky, .-cholesky

    .section .note.GNU-stack,"",@progbits
