/* trmm:  B <- alpha * A^T * B
 *
 * A is an m x m unit lower triangular matrix (row-major, diagonal = 1,
 * only entries below the diagonal are used).  B is an m x n row-major
 * matrix, overwritten in place.
 *
 * Mathematically, row i of the result is:
 *      B(i,:) <- alpha * ( B(i,:) + sum_{k=i+1}^{m-1} A(k,i) * B(k,:) )
 * Because B is updated in place, rows are processed top to bottom
 * (i = 0 .. m-1); each row is finished (including the alpha scaling)
 * before it could be read as an operand of an earlier... no, rather each
 * result row only reads original rows strictly below it, which have not
 * been modified yet.
 *
 * System V ABI:  m = rdi, n = rsi, alpha = xmm0, A = rdx, B = rcx.
 * Uses AVX/AVX2 (4 doubles per vector), no external calls.
 */
    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    pushq   %rbx
    xorl    %r8d, %r8d          /* r8  = i = 0                       */
    movq    %rcx, %r9           /* r9  = &B[i*n] (row i of B)        */
    vbroadcastsd %xmm0, %ymm4   /* ymm4 = alpha in all 4 lanes       */

    .p2align 4
1:                              /* ---- outer loop over i ---- */
    cmpq    %rdi, %r8
    jge     5f

    leaq    1(%r8), %r10        /* r10 = k = i + 1                   */
    movq    %r10, %rax
    imulq   %rdi, %rax
    addq    %r8, %rax
    leaq    (%rdx,%rax,8), %r11 /* r11 = &A[(i+1)*m + i] = &A[k][i]  */
    leaq    (%r9,%rsi,8), %rbx  /* rbx = &B[(i+1)*n]    = &B[k][0]   */

    .p2align 4
2:                              /* ---- loop over k = i+1 .. m-1 ---- */
    cmpq    %rdi, %r10
    jge     3f
    vbroadcastsd (%r11), %ymm3  /* ymm3 = A[k][i] in all 4 lanes     */
    xorl    %eax, %eax          /* rax = j = 0                       */

    .p2align 4
6:                              /* vector part: 4 columns at a time  */
    movq    %rsi, %rcx
    subq    %rax, %rcx          /* remaining columns in this row     */
    cmpq    $4, %rcx
    jl      7f
    vmovupd (%r9,%rax,8), %ymm1 /* B[i][j..j+3]                      */
    vmovupd (%rbx,%rax,8), %ymm2/* B[k][j..j+3]                      */
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r9,%rax,8)
    addq    $4, %rax
    jmp     6b
7:                              /* scalar tail: 0..3 columns         */
    cmpq    %rsi, %rax
    jge     8f
    vmovsd  (%r9,%rax,8), %xmm1
    vmovsd  (%rbx,%rax,8), %xmm2
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r9,%rax,8)
    addq    $1, %rax
    jmp     7b
8:
    addq    $1, %r10            /* k++                               */
    leaq    (%r11,%rdi,8), %r11 /* &A[k+1][i]  (row stride = m)      */
    leaq    (%rbx,%rsi,8), %rbx /* &B[k+1][0]  (row stride = n)      */
    jmp     2b

3:                              /* ---- scale row i by alpha ---- */
    xorl    %eax, %eax          /* j = 0                             */
    .p2align 4
9:
    movq    %rsi, %rcx
    subq    %rax, %rcx
    cmpq    $4, %rcx
    jl      10f
    vmovupd (%r9,%rax,8), %ymm1
    vmulpd  %ymm4, %ymm1, %ymm1
    vmovupd %ymm1, (%r9,%rax,8)
    addq    $4, %rax
    jmp     9b
10:
    cmpq    %rsi, %rax
    jge     11f
    vmovsd  (%r9,%rax,8), %xmm1
    vmulsd  %xmm4, %xmm1, %xmm1
    vmovsd  %xmm1, (%r9,%rax,8)
    addq    $1, %rax
    jmp     10b
11:
    addq    $1, %r8             /* i++                               */
    leaq    (%r9,%rsi,8), %r9   /* next row of B                     */
    jmp     1b

5:
    vzeroupper
    popq    %rbx
    ret
    .size   trmm, .-trmm

    .section .note.GNU-stack,"",@progbits
