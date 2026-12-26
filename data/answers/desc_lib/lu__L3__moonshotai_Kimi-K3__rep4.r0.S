/* long lu(long n, double *A, long *ipiv)
 *   rdi = n, rsi = A (row-major n x n), rdx = ipiv
 *
 * LU factorisation with partial pivoting, in place.
 * Returns k+1 for the first column whose largest entry was zero, else 0.
 *
 * Register use:
 *   rbx = k            r12 = n            r13 = A
 *   r14 = ipiv         r15 = return value rbp = row stride (n*8 bytes)
 *   r8  = &A[k][k]     xmm15 = |.| mask
 */
    .text
    .globl  lu
    .type   lu, @function
lu:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              /* n                         */
    movq    %rsi, %r13              /* A                         */
    movq    %rdx, %r14              /* ipiv                      */
    xorl    %r15d, %r15d            /* result = 0                */
    movq    %r12, %rbp
    shlq    $3, %rbp                /* row stride in bytes       */

    vpcmpeqd %xmm15, %xmm15, %xmm15
    vpsrlq  $1, %xmm15, %xmm15      /* 0x7fff...: absolute mask  */

    xorl    %ebx, %ebx              /* k = 0                     */

.Lcol:
    cmpq    %r12, %rbx
    jge     .Ldone

    /* r8 = &A[k][k] = A + (k*n + k)*8 */
    movq    %rbx, %rax
    imulq   %r12, %rax
    addq    %rbx, %rax
    leaq    (%r13,%rax,8), %r8

    /* ---- pivot search over rows k..n-1 of column k ---- */
    vmovsd  (%r8), %xmm2
    vandpd  %xmm15, %xmm2, %xmm2    /* max = |A[k][k]|           */
    movq    %rbx, %r9               /* p = k                     */
    leaq    (%r8,%rbp), %r10        /* &A[i][k]                  */
    leaq    1(%rbx), %rcx           /* i = k+1                   */
.Lfind:
    cmpq    %r12, %rcx
    jge     .Lfind_done
    vmovsd  (%r10), %xmm3
    vandpd  %xmm15, %xmm3, %xmm3    /* val = |A[i][k]|           */
    vucomisd %xmm2, %xmm3           /* val ? max                 */
    jbe     .Lfind_next             /* keep first on ties        */
    vmovapd %xmm3, %xmm2
    movq    %rcx, %r9
.Lfind_next:
    addq    %rbp, %r10
    incq    %rcx
    jmp     .Lfind
.Lfind_done:

    movq    %r9, (%r14,%rbx,8)      /* ipiv[k] = p               */

    vxorpd  %xmm0, %xmm0, %xmm0
    vucomisd %xmm0, %xmm2           /* max == 0 ?                */
    je      .Lzero_pivot

    /* ---- swap rows k and p over their full length ---- */
    cmpq    %rbx, %r9
    je      .Lno_swap
    movq    %rbx, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %rsi     /* row k                     */
    movq    %r9, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %rdi     /* row p                     */
    xorl    %ecx, %ecx              /* column index              */
    movq    %r12, %rax
    andq    $-4, %rax               /* n rounded down to 4       */
.Lswap4:
    cmpq    %rax, %rcx
    jge     .Lswap1
    vmovupd (%rsi,%rcx,8), %ymm0
    vmovupd (%rdi,%rcx,8), %ymm1
    vmovupd %ymm1, (%rsi,%rcx,8)
    vmovupd %ymm0, (%rdi,%rcx,8)
    addq    $4, %rcx
    jmp     .Lswap4
.Lswap1:
    cmpq    %r12, %rcx
    jge     .Lno_swap
    vmovsd  (%rsi,%rcx,8), %xmm0
    vmovsd  (%rdi,%rcx,8), %xmm1
    vmovsd  %xmm1, (%rsi,%rcx,8)
    vmovsd  %xmm0, (%rdi,%rcx,8)
    incq    %rcx
    jmp     .Lswap1
.Lno_swap:

    /* ---- divide entries below diagonal in column k by the pivot ---- */
    vmovsd  (%r8), %xmm2            /* pivot = A[k][k]           */
    leaq    1(%rbx), %rcx           /* i = k+1                   */
    leaq    (%r8,%rbp), %r10        /* &A[i][k]                  */
.Ldiv:
    cmpq    %r12, %rcx
    jge     .Ldiv_done
    vmovsd  (%r10), %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10)
    addq    %rbp, %r10
    incq    %rcx
    jmp     .Ldiv
.Ldiv_done:

    /* ---- update columns k+1..n-1 of rows k+1..n-1 ---- */
    leaq    8(%r8), %r9             /* &A[k][k+1]                */
    leaq    1(%rbx), %rcx           /* i = k+1                   */
    leaq    (%r8,%rbp), %r10        /* &A[i][k]                  */
.Lrow:
    cmpq    %r12, %rcx
    jge     .Lnext_col
    vbroadcastsd (%r10), %ymm4      /* factor = A[i][k]          */
    leaq    8(%r10), %r11           /* &A[i][k+1]                */
    movq    %r12, %rsi
    subq    %rbx, %rsi
    decq    %rsi                    /* count = n-k-1             */
    movq    %rsi, %rdi
    andq    $-4, %rdi               /* count rounded down to 4   */
    xorl    %edx, %edx              /* j offset                  */
.Lupd4:
    cmpq    %rdi, %rdx
    jge     .Lupd1
    vmovupd (%r9,%rdx,8), %ymm0
    vmovupd (%r11,%rdx,8), %ymm1
    vmulpd  %ymm0, %ymm4, %ymm2
    vsubpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r11,%rdx,8)
    addq    $4, %rdx
    jmp     .Lupd4
.Lupd1:
    cmpq    %rsi, %rdx
    jge     .Lrow_next
    vmovsd  (%r9,%rdx,8), %xmm0
    vmovsd  (%r11,%rdx,8), %xmm1
    vmulsd  %xmm0, %xmm4, %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r11,%rdx,8)
    incq    %rdx
    jmp     .Lupd1
.Lrow_next:
    addq    %rbp, %r10
    incq    %rcx
    jmp     .Lrow

.Lzero_pivot:
    testq   %r15, %r15              /* remember first zero col   */
    jne     .Lnext_col
    leaq    1(%rbx), %r15

.Lnext_col:
    incq    %rbx
    jmp     .Lcol

.Ldone:
    vzeroupper
    movq    %r15, %rax
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   lu, .-lu

    .section .note.GNU-stack,"",@progbits
