/* trmm: B = alpha * (unit_lower(A) applied from below) * B, in-place on B.
 *
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 *   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 *
 * Iterate i ascending (rows k>i of B still hold their original values when
 * row i is read), k ascending, j innermost (vectorized 4-wide, with 2-wide
 * and scalar residue steps). Row i is scaled by alpha in a separate pass
 * after its k loop (so the empty-k case i=m-1 is also covered). A is only
 * ever dereferenced at A[k*m+i] with k>i (strictly lower triangle).
 */
    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    leaq    0(,%rsi,8), %r8         /* r8  = n*8 (B row byte stride)       */
    leaq    0(,%rdi,8), %r9         /* r9  = m*8 (A column-step stride)    */
    movq    %rsi, %rax
    andq    $-4, %rax               /* n & ~3                              */
    leaq    0(,%rax,8), %r11        /* r11 = vector byte bound             */
    vbroadcastsd %xmm0, %ymm0       /* ymm0 = (alpha,alpha,alpha,alpha)    */

    movq    %rcx, %r14              /* r14 = &B[i*n]   (i = 0)             */
    leaq    (%rdx,%r9), %r13        /* r13 = &A[(i+1)*m+i]  (i = 0)        */

    xorl    %ebx, %ebx              /* i = 0 */
.Li_loop:
    cmpq    %rdi, %rbx
    jge     .Lall_done

    leaq    1(%rbx), %r12           /* k = i+1 */
    leaq    (%r14,%r8), %r15        /* r15 = &B[k*n] = row i+1 of B        */
    movq    %r13, %rax              /* rax = &A[k*m+i]                     */

.Lk_loop:
    cmpq    %rdi, %r12              /* while (k < m) */
    jge     .Lk_done

    vbroadcastsd (%rax), %ymm1      /* ymm1 = (a,a,a,a), a = A[k*m+i]      */

    /* B[i*n+j] += a * B[k*n+j] for all j, 4 lanes at a time */
    xorl    %r10d, %r10d
.Lj_vec:
    cmpq    %r11, %r10
    jae     .Lj_tail2
    vmovupd (%r15,%r10), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r14,%r10), %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%r10)
    addq    $32, %r10
    jmp     .Lj_vec
.Lj_tail2:
    testq   $2, %rsi                /* n & 2: one 128-bit step */
    je      .Lj_tail1
    vmovupd (%r15,%r10), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm2
    vaddpd  (%r14,%r10), %xmm2, %xmm2
    vmovupd %xmm2, (%r14,%r10)
    addq    $16, %r10
.Lj_tail1:
    testq   $1, %rsi                /* n & 1: one scalar step */
    je      .Lj_done
    vmovsd  (%r15,%r10), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r14,%r10), %xmm2, %xmm2
    vmovsd  %xmm2, (%r14,%r10)
.Lj_done:
    addq    %r8, %r15               /* next B row (k+1)                    */
    addq    %r9, %rax               /* next A element down column i        */
    incq    %r12
    jmp     .Lk_loop
.Lk_done:

    /* B[i*n+j] *= alpha for all j (runs even when the k loop had 0 trips) */
    xorl    %r10d, %r10d
.Ls_vec:
    cmpq    %r11, %r10
    jae     .Ls_tail2
    vmovupd (%r14,%r10), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%r10)
    addq    $32, %r10
    jmp     .Ls_vec
.Ls_tail2:
    testq   $2, %rsi
    je      .Ls_tail1
    vmovupd (%r14,%r10), %xmm2
    vmulpd  %xmm0, %xmm2, %xmm2
    vmovupd %xmm2, (%r14,%r10)
    addq    $16, %r10
.Ls_tail1:
    testq   $1, %rsi
    je      .Ls_done
    vmovsd  (%r14,%r10), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r14,%r10)
.Ls_done:

    addq    %r8, %r14               /* &B[(i+1)*n]                         */
    leaq    8(%r13,%r9), %r13       /* A-start advances by (m+1)*8         */
    incq    %rbx
    jmp     .Li_loop

.Lall_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret
    .size   trmm, .-trmm
