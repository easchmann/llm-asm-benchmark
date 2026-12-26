/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 *   B := alpha * (A^T * B)
 *
 * A is m x m, row-major and unit lower triangular: the diagonal is taken to be
 * 1, only entries A[k][i] with k > i are read, all other entries are ignored.
 * B is m x n, row-major, updated in place.
 *
 * Row i of the result is
 *      B[i] := alpha * ( B[i] + sum_{k=i+1..m-1} A[k][i] * B[k] )
 * Rows are processed with increasing i, so every row k > i is still untouched
 * when row i is updated, which makes the in-place update correct.
 *
 * The columns are processed in blocks of 32.  This does not change the result
 * (columns are independent) but keeps the touched rows of B in cache.
 *
 * System V AMD64:  rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 *
 * Registers:
 *   rdi  m (const)               rsi  n (const)
 *   rdx  A base (const)          rcx  B base (const)
 *   ymm0 alpha in all lanes      ymm2 A[k][i] in all lanes
 *   r12  jb (block start col)    r13  jend (block end col, exclusive)
 *   r14  vecEnd = jend & ~3      rbx  j (column)
 *   r9   i                       r8   &B[i][0]
 *   r11  k                       r10  &B[k][0]
 *   rax  &A[i+1][i] (row anchor) r15  &A[k][i] (walking)
 *   rbx, r12..r15 are callee-saved and are preserved.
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

        /* ymm0 := alpha in all four 64-bit lanes (xmm0[0] keeps alpha) */
        vmovddup        %xmm0, %xmm0
        vinsertf128     $1, %xmm0, %ymm0, %ymm0

        xorl    %r12d, %r12d            /* jb = 0 */

        /* ------------------- column blocks: jb += 32 ------------------- */
.Lblk:
        cmpq    %rsi, %r12
        jge     .Ldone

        leaq    32(%r12), %r13          /* r13 = jb + 32 */
        cmpq    %rsi, %r13
        cmovg   %rsi, %r13              /* r13 = jend = min(jb+32, n) */
        movq    %r13, %r14
        andq    $-4, %r14               /* r14 = vecEnd = jend & ~3 */

        movq    %rcx, %r8               /* r8  = &B[i][0], i = 0 */
        xorl    %r9d, %r9d              /* r9  = i = 0 */
        leaq    (%rdx,%rdi,8), %rax     /* rax = &A[i+1][i] for i = 0 */

        /* --------------------- rows i = 0 .. m-1 ----------------------- */
.Li:
        cmpq    %rdi, %r9
        jge     .Lnextblk

        leaq    1(%r9), %r11            /* r11 = k = i+1 */
        cmpq    %rdi, %r11
        jge     .Lscale                 /* nothing below the diagonal */

        leaq    (%r8,%rsi,8), %r10      /* r10 = &B[k][0] */
        movq    %rax, %r15              /* r15 = &A[k][i] */

        /* ---------------- k = i+1 .. m-1 : accumulate ------------------ */
.Lk:
        vbroadcastsd    (%r15), %ymm2   /* ymm2 = A[k][i] in all lanes */

        movq    %r12, %rbx              /* j = jb */

        /* vector part: 4 doubles per step */
.Lkv:
        cmpq    %r14, %rbx
        jge     .Lks
        vmovupd         (%r8,%rbx,8),  %ymm3
        vmovupd         (%r10,%rbx,8), %ymm4
        vmulpd          %ymm2, %ymm4, %ymm4      /* A[k][i] * B[k][..] */
        vaddpd          %ymm3, %ymm4, %ymm3      /* + B[i][..] */
        vmovupd         %ymm3, (%r8,%rbx,8)
        addq    $4, %rbx
        jmp     .Lkv

        /* scalar tail */
.Lks:
        cmpq    %r13, %rbx
        jge     .Lknext
        vmovsd          (%r8,%rbx,8),  %xmm3
        vmovsd          (%r10,%rbx,8), %xmm4
        vmulsd          %xmm2, %xmm4, %xmm4
        vaddsd          %xmm3, %xmm4, %xmm3
        vmovsd          %xmm3, (%r8,%rbx,8)
        incq    %rbx
        jmp     .Lks

.Lknext:
        incq    %r11
        cmpq    %rdi, %r11
        jge     .Lscale
        leaq    (%r10,%rsi,8), %r10     /* &B[k][0]   -> &B[k+1][0]   */
        leaq    (%r15,%rdi,8), %r15     /* &A[k][i]   -> &A[k+1][i]    */
        jmp     .Lk

        /* ------------------- scale row i by alpha ---------------------- */
.Lscale:
        movq    %r12, %rbx              /* j = jb */

.Lsv:
        cmpq    %r14, %rbx
        jge     .Lss
        vmovupd         (%r8,%rbx,8), %ymm3
        vmulpd          %ymm0, %ymm3, %ymm3
        vmovupd         %ymm3, (%r8,%rbx,8)
        addq    $4, %rbx
        jmp     .Lsv

.Lss:
        cmpq    %r13, %rbx
        jge     .Lnextrow
        vmovsd          (%r8,%rbx,8), %xmm3
        vmulsd          %xmm0, %xmm3, %xmm3
        vmovsd          %xmm3, (%r8,%rbx,8)
        incq    %rbx
        jmp     .Lss

        /* ------------------- advance to the next row ------------------- */
.Lnextrow:
        incq    %r9
        leaq    (%r8,%rsi,8), %r8       /* &B[i][0]   -> &B[i+1][0]    */
        leaq    8(%rax,%rdi,8), %rax    /* &A[i+1][i] -> &A[i+2][i+1]  */
        jmp     .Li

.Lnextblk:
        addq    $32, %r12
        jmp     .Lblk

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   trmm, .-trmm
