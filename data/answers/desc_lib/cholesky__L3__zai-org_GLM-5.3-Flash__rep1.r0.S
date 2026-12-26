/* cholesky.S -- Cholesky factorisation of a symmetric n x n matrix (row major).
 *
 * long cholesky(long n, double *A)
 *
 * Reads only the lower triangle of A, overwrites it with L (Cholesky factor)
 * and returns 0.  If the matrix is not positive definite, returns k+1 where
 * k is the index of the first diagonal element whose squared value is <= 0
 * (i.e. the leading (k+1)x(k+1) block is not positive definite).
 *
 * GNU assembler, AT&T syntax, System V AMD64 ABI.  Uses AVX (no AVX-512).
 * Algorithvel (Cholesky–Banachielewicz, row by row):
 *
 *   for i = 0 .. n-1:
 *     for j = 0 .. i:
 *       s = A[i][j] - sum_{k<j} A[i][k]*A[j][k]
 *       if i == j:  if s <= 0 -> not PD, return i+1
 *                   A[i][i] = sqrt(s)
 *       else:       A[i][j] = s / A[j][j]
 */

    .text
    .globl  cholesky
    .type   cholesky, @function
    .p2align 4
cholesky:
    endbr64
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12                /* r12 = n                          */
    mov     %rsi, %r13                /* r13 = A                          */
    xor     %ebp, %ebp                /* rbp = i = 0                      */

.Li_loop:
    cmp     %r12, %rbp                /* i >= n ?                         */
    jge     .Lok
    mov     %rbp, %rax
    imul    %r12, %rax                /* rax = i*n                        */
    lea     (%r13,%rax,8), %r14       /* r14 = &A[i*n]  (row i)           */
    xor     %ebx, %ebx                /* rbx = j = 0                      */

.Lj_loop:
    cmp     %rbp, %rbx                /* j > i ? -> row done              */
    jg      .Lnext_i
    mov     %rbx, %rax
    imul    %r12, %rax                /* rax = j*n                        */
    lea     (%r13,%rax,8), %r15       /* r15 = &A[j*n]  (row j)           */

    vmovsd  (%r14,%rbx,8), %xmm0      /* xmm0 = sum = A[i][j]             */
    vxorpd  %ymm2, %ymm2, %ymm2       /* ymm2 = 4-wide dot accumulator    */
    vxorpd  %xmm3, %xmm3, %xmm3       /* xmm3 = scalar tail accumulator   */

    xor     %ecx, %ecx                /* rcx = k = 0                      */
    mov     %rbx, %r8
    sub     $4, %r8                   /* r8 = j - 4  (last full block)    */
    cmp     %r8, %rcx
    jg      .Lk_tail

.Lk_vec:                              /* 4-wide AVX dot product loop      */
    vmovupd (%r14,%rcx,8), %ymm5      /* A[i][k..k+3]                     */
    vmovupd (%r15,%rcx,8), %ymm6      /* A[j][k..k+3]                     */
    vmulpd  %ymm6, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    add     $4, %rcx
    cmp     %r8, %rcx
    jle     .Lk_vec

.Lk_tail:
    cmp     %rbx, %rcx                /* tail: k < j ?                    */
    jge     .Lk_end
.Lk_tail_loop:
    vmovsd  (%r14,%rcx,8), %xmm1      /* A[i][k]                          */
    vmulsd  (%r15,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    inc     %rcx
    cmp     %rbx, %rcx
    jl      .Lk_tail_loop

.Lk_end:
    vextractf128 $1, %ymm2, %xmm1     /* xmm1 = [p2, p3]                  */
    vaddpd  %xmm1, %xmm2, %xmm1       /* xmm1 = [p0+p2, p1+p3]            */
    vhaddpd %xmm1, %xmm1, %xmm1       /* xmm1[0] = p0+p1+p2+p3            */
    vaddsd  %xmm3, %xmm1, %xmm1       /* add scalar tail sum              */
    vsubsd  %xmm1, %xmm0, %xmm0       /* sum -= dot                       */

    cmp     %rbp, %rbx                /* j == i ?                         */
    je      .Ldiag
    /* off-diagonal: A[i][j] = sum / L[j][j] */
    vmovsd  (%r15,%rbx,8), %xmm1      /* L[j][j] = A[j][j]                */
    vdivsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%rbx,8)
    inc     %rbx
    jmp     .Lj_loop

.Ldiag:
    /* diagonal: need sum > 0, A[i][i] = sqrt(sum) */
    vxorpd  %xmm4, %xmm4, %xmm4
    vcomisd %xmm4, %xmm0              /* compare sum with 0.0             */
    jbe     .Lfail                    /* sum <= 0 or NaN -> not pos.def.  */
    vsqrtsd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%rbx,8)

.Lnext_i:
    inc     %rbp
    jmp     .Li_loop

.Lok:
    xor     %eax, %eax                /* return 0                         */
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.Lfail:
    lea     1(%rbp), %rax             /* return i + 1                     */
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   cholesky, . - cholesky
    .section .note.GNU-stack,"",@progbits
