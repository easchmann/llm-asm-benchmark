/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * System V calling convention:
 *      rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Layout: element (i,j,k) -> base + ((i*n + j)*n + k)*8
 *      plane stride pl = n*n*8 bytes,  row stride rw = n*8 bytes
 *
 * Each time step performs two Jacobi sweeps over the interior:
 *      B <- f(A)   then   A <- f(B)
 * where
 *      f(x)[i][j][k] = x[i][j][k]
 *        + 0.125*(x[i+1][j][k] - 2*x[i][j][k] + x[i-1][j][k])
 *        + 0.125*(x[i][j+1][k] - 2*x[i][j][k] + x[i][j-1][k])
 *        + 0.125*(x[i][j][k+1] - 2*x[i][j][k] + x[i][j][k-1])
 *
 * The k direction is vectorised with AVX (4 doubles per ymm) and the
 * rest of the elements are handled with scalar AVX instructions.
 * The arithmetic is performed in the exact order of the formula above
 * (no reassociation, no fusing), and 2*c is formed with an addition so
 * it is exact, hence the results match the naive double code bit for bit.
 *
 * Permanent registers during the sweeps:
 *      rbx = n
 *      rbp = A,  r12 = B
 *      r13 = rw = n*8,   r14 = -rw
 *      r15 = pl = n*n*8, r8  = -pl
 *      ymm5 = 0.125 broadcast (used as %xmm5 in the scalar tail)
 * Scratch registers:
 *      rax/rcx : source/destination plane pointer at (i,0,0)
 *      rdx/r11 : source/destination pointer at (i,j,k)
 *      r9      : &(i,j,n-1), i.e. first *invalid* k of the row
 *      r10     : lowest address of the row that may begin a vector chunk
 *      rdi/rsi : remaining i / j rows
 *
 * A vector chunk of 4 elements starting at kptr is legal iff
 *      kptr + 24 <= &(i,j,n-2)   <=>   kptr <= r9 - 32  <=>  kptr <= r10
 * which is exactly the test used in the vector loop, so no data outside
 * the array is ever touched (the k+1 load of the last chunk reaches
 * only up to &(i,j,n-1)).
 *
 * The macro "sweep" implements one full pass; it is instantiated twice
 * (A->B and B->A), therefore the file contains no function calls.
 */

    .section    .rodata
    .p2align    3
.Lc0125:
    .double     0.125

    .text

    /* sweep srcb, dstb :  dst interior <- f(src interior)          */
    .macro  sweep   srcb, dstb

    leaq    (\srcb, %r15), %rax     /* source plane pointer, i = 1  */
    leaq    (\dstb, %r15), %rcx     /* destin plane pointer, i = 1  */
    leaq    -2(%rbx), %rdi          /* i rows left = n-2            */

.Ls_i\@:
    leaq    -2(%rbx), %rsi          /* j rows left = n-2            */
    leaq    (%rax, %r13), %rdx      /* rdx = &(i,j,0) in source     */
    leaq    (%rcx, %r13), %r11      /* r11 = &(i,j,0) in destin     */

.Ls_j\@:
    leaq    -8(%rdx, %r13), %r9     /* r9  = &(i,j,n-1)             */
    leaq    8(%rdx), %rdx           /* -> k = 1                     */
    leaq    8(%r11), %r11           /* -> k = 1                     */
    leaq    -32(%r9), %r10          /* last chunk start position    */
    cmpq    %r10, %rdx
    ja      .Ls_scal\@              /* no full 4-wide chunk fits    */

.Ls_vec\@:
    /* centre */
    vmovupd (%rdx), %ymm0
    vaddpd  %ymm0, %ymm0, %ymm4             /* 2*centre (exact)     */

    /* i direction:  ti = (A[i+1] - 2c) + A[i-1]                    */
    vmovupd (%rdx,%r15), %ymm1
    vsubpd  %ymm4, %ymm1, %ymm1
    vaddpd  (%rdx,%r8), %ymm1, %ymm1

    /* j direction:  tj = (A[j+1] - 2c) + A[j-1]                    */
    vmovupd (%rdx,%r13), %ymm2
    vsubpd  %ymm4, %ymm2, %ymm2
    vaddpd  (%rdx,%r14), %ymm2, %ymm2

    /* k direction:  tk = (A[k+1] - 2c) + A[k-1]                    */
    vmovupd 8(%rdx), %ymm3
    vsubpd  %ymm4, %ymm3, %ymm3
    vaddpd  -8(%rdx), %ymm3, %ymm3

    /* c + 0.125*ti + 0.125*tj + 0.125*tk  (left to right)          */
    vmulpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm5, %ymm2, %ymm2
    vmulpd  %ymm5, %ymm3, %ymm3
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    vmovupd %ymm0, (%r11)

    leaq    32(%rdx), %rdx
    leaq    32(%r11), %r11
    cmpq    %r10, %rdx
    jbe     .Ls_vec\@

.Ls_scal\@:
    cmpq    %r9, %rdx
    jae     .Ls_jdone\@

.Ls_sl\@:
    /* scalar element at k = (rdx - row_base)/8                     */
    vmovsd  (%rdx), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm4

    vmovsd  (%rdx,%r15), %xmm1
    vsubsd  %xmm4, %xmm1, %xmm1
    vaddsd  (%rdx,%r8), %xmm1, %xmm1

    vmovsd  (%rdx,%r13), %xmm2
    vsubsd  %xmm4, %xmm2, %xmm2
    vaddsd  (%rdx,%r14), %xmm2, %xmm2

    vmovsd  8(%rdx), %xmm3
    vsubsd  %xmm4, %xmm3, %xmm3
    vaddsd  -8(%rdx), %xmm3, %xmm3

    vmulsd  %xmm5, %xmm1, %xmm1
    vmulsd  %xmm5, %xmm2, %xmm2
    vmulsd  %xmm5, %xmm3, %xmm3
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0

    vmovsd  %xmm0, (%r11)

    addq    $8, %rdx
    addq    $8, %r11
    cmpq    %r9, %rdx
    jb      .Ls_sl\@

/* row finished: rdx = &(i,j,n-1)  ->  next row starts at rdx+8       */
.Ls_jdone\@:
    decq    %rsi
    je      .Ls_idone\@
    leaq    8(%rdx), %rdx
    leaq    8(%r11), %r11
    jmp     .Ls_j\@

.Ls_idone\@:
    decq    %rdi
    je      .Ls_done\@
    leaq    (%rax, %r15), %rax
    leaq    (%rcx, %r15), %rcx
    jmp     .Ls_i\@

.Ls_done\@:
    .endm

    .globl  heat3d
    .type   heat3d, @function

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                /* 16-byte alignment + tsteps slot */

    movq    %rdi, (%rsp)            /* tsteps counter                 */
    movq    %rsi, %rbx              /* n                              */
    movq    %rdx, %rbp              /* A                              */
    movq    %rcx, %r12              /* B                              */

    leaq    (,%rsi,8), %r13         /* rw  = n*8                      */
    movq    %r13, %r14
    negq    %r14                    /* -rw                            */
    imulq   %r13, %rsi              /* pl  = n*rw = n*n*8             */
    movq    %rsi, %r15
    movq    %r15, %r8
    negq    %r8                     /* -pl                            */

    vbroadcastsd    .Lc0125(%rip), %ymm5

.Ltstep:
    sweep   %rbp, %r12              /* sweep A -> B                   */
    sweep   %r12, %rbp              /* sweep B -> A                   */

    decq    (%rsp)
    jg      .Ltstep

    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   heat3d, .-heat3d
