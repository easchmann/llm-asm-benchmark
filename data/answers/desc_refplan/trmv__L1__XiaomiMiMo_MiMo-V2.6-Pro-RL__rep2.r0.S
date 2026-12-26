/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 * Lower-triangular matrix-vector product, L stored row-major.
 * y[i] = sum_{j=0}^{i} L[i][j] * x[j]
 *
 * Registers:
 *   rdi = n
 *   rsi = current row of L (advances by 8*n per row)
 *   rdx = x
 *   rcx = y
 *   rax = 8*n (row stride)
 *   r8  = i,  r9 = j,  r10 = i+1 (used columns),  r11 = (i+1) & -4
 *   ymm0 = 4-lane accumulator, ymm1/xmm2 temporaries
 */

    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    movq    %rdi, %rax          /* rax = n                */
    shlq    $3, %rax            /* rax = 8*n = row stride */
    xorl    %r8d, %r8d          /* i = 0                  */

.Lrow:
    cmpq    %rdi, %r8
    jge     .Ldone

    leaq    1(%r8), %r10        /* r10 = i+1              */
    movq    %r10, %r11
    andq    $-4, %r11           /* r11 = ((i+1)/4)*4      */

    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r9d, %r9d          /* j = 0                  */

    testq   %r11, %r11
    je      .Lreduce

.Lvec:
    vmovupd (%rsi,%r9,8), %ymm1
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0
    addq    $4, %r9
    cmpq    %r11, %r9
    jb      .Lvec

.Lreduce:
    /* ymm0 = [s0 s1 s2 s3]  ->  xmm1[0] = s0+s1+s2+s3 */
    vextractf128 $1, %ymm0, %xmm1       /* [s2 s3]        */
    vaddpd  %xmm0, %xmm1, %xmm1         /* [s0+s2 s1+s3]  */
    vunpckhpd %xmm1, %xmm1, %xmm2       /* [s1+s3 s0+s2]  */
    vaddsd  %xmm2, %xmm1, %xmm1         /* total          */

.Ltail:
    cmpq    %r10, %r9
    jge     .Lstore
    vmovsd  (%rsi,%r9,8), %xmm2
    vmulsd  (%rdx,%r9,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    incq    %r9
    jmp     .Ltail

.Lstore:
    vmovsd  %xmm1, (%rcx,%r8,8)         /* y[i] = sum      */
    addq    %rax, %rsi                  /* next row of L   */
    incq    %r8
    jmp     .Lrow

.Ldone:
    vzeroupper
    ret
    .size   trmv, .-trmv
