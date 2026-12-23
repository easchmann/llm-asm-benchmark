/*  mm3 - G = (A*B) * (C*D)
 *
 *  void mm3(long ni, long nj, long nk, long nl, long nm,
 *           double *E, const double *A, const double *B,
 *           double *F, const double *C, const double *D, double *G);
 *
 *  Row-major layouts:  A: ni x nk   B: nk x nj   C: nj x nm   D: nm x nl
 *                      E: ni x nj   F: nj x nl   G: ni x nl
 *
 *  E = A*B ,  F = C*D ,  G = E*F .
 *
 *  All three products use the same kernel
 *
 *      M[i][j] = sum(k = 0 .. K-1) X[i][k] * Y[k][j]
 *
 *  The destination row is processed 8 columns at a time with two 256-bit
 *  accumulators (AVX), a scalar loop covers the 0..7 trailing columns.
 *  Each output element is summed over k in increasing order in exactly one
 *  register with a separate multiply and add, so the results are the same as
 *  a naive scalar reference.
 *
 *  Register map of the kernel (all clobbered):
 *      %rcx = rows left                %rbx = K (inner dimension)
 *      %r12 = column stride in bytes (= n3*8)
 *      %r13 = X base                   %r14 = Y base
 *      %rsi = current X row            %rdi = current M row/column ptr
 *      %rax = end of M row             %r8  = last 8-column start of M row
 *      %rdx = current Y column ptr
 *      %r9 %r10 %r11 = k-loop pointers/counter
 */

        .text

        .macro  MTTILE
1:      /* ---- row loop ---- */
        leaq    (%rdi,%r12), %rax           /* rax = end of destination row  */
        leaq    -64(%rax), %r8              /* r8  = Mrow + (n3-8)*8         */
        movq    %r14, %rdx                  /* y column pointer = Y base     */
        cmpq    %r8, %rdi
        ja      4f                          /* fewer than 8 columns left     */

2:      /* ---- 8-column block ---- */
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        movq    %rsi, %r9                   /* ap = X row                    */
        movq    %rdx, %r10                  /* yp = Y column                 */
        movq    %rbx, %r11                  /* k = K                         */
3:      vbroadcastsd (%r9), %ymm0           /* a = X[i][k]                   */
        vmovupd (%r10), %ymm1               /* Y[k][j..j+3]                  */
        vmovupd 32(%r10), %ymm2             /* Y[k][j+4..j+7]                */
        vmulpd  %ymm1, %ymm0, %ymm1
        vmulpd  %ymm2, %ymm0, %ymm2
        vaddpd  %ymm1, %ymm3, %ymm3
        vaddpd  %ymm2, %ymm4, %ymm4
        addq    %r12, %r10                  /* yp += columns of Y            */
        addq    $8, %r9                     /* next X element                */
        decq    %r11
        jnz     3b
        vmovupd %ymm3, (%rdi)               /* M[i][j..j+3]                  */
        vmovupd %ymm4, 32(%rdi)             /* M[i][j+4..j+7]                */
        addq    $64, %rdi
        addq    $64, %rdx
        cmpq    %r8, %rdi
        jbe     2b

4:      /* ---- scalar tail (the last 0..7 columns) ---- */
        cmpq    %rax, %rdi
        jae     6f
5:      vxorpd  %xmm5, %xmm5, %xmm5
        movq    %rsi, %r9
        movq    %rdx, %r10
        movq    %rbx, %r11
7:      vmovsd  (%r9), %xmm0                /* a = X[i][k]                   */
        vmulsd  (%r10), %xmm0, %xmm0        /* a * Y[k][j]                   */
        vaddsd  %xmm0, %xmm5, %xmm5
        addq    %r12, %r10
        addq    $8, %r9
        decq    %r11
        jnz     7b
        vmovsd  %xmm5, (%rdi)
        addq    $8, %rdi
        addq    $8, %rdx
        cmpq    %rax, %rdi
        jb      5b

6:      /* ---- next row ---- */
        leaq    (%rsi,%rbx,8), %rsi         /* X row += K*8                  */
        decq    %rcx
        jnz     1b
        .endm


        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbp
        movq    %rsp, %rbp
        subq    $64, %rsp

        /* save register arguments in the frame             */
        movq    %rdi, -8(%rbp)              /* ni           */
        movq    %rsi, -16(%rbp)             /* nj           */
        movq    %rdx, -24(%rbp)             /* nk           */
        movq    %rcx, -32(%rbp)             /* nl           */
        movq    %r8,  -40(%rbp)             /* nm           */
        movq    %r9,  -48(%rbp)             /* E            */

        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        /* ================= E = A * B =====================
           (ni x nk) * (nk x nj) -> (ni x nj)                */
        movq    -8(%rbp),  %rcx             /* rows = ni    */
        movq    -24(%rbp), %rbx             /* K    = nk    */
        movq    -16(%rbp), %r12
        shlq    $3, %r12                    /* stride = nj*8 */
        movq    16(%rbp),  %r13             /* X = A        */
        movq    24(%rbp),  %r14             /* Y = B        */
        movq    -48(%rbp), %rdi             /* M = E        */
        movq    %r13, %rsi
        MTTILE

        /* ================= F = C * D =====================
           (nj x nm) * (nm x nl) -> (nj x nl)                */
        movq    -16(%rbp), %rcx             /* rows = nj    */
        movq    -40(%rbp), %rbx             /* K    = nm    */
        movq    -32(%rbp), %r12
        shlq    $3, %r12                    /* stride = nl*8 */
        movq    40(%rbp),  %r13             /* X = C        */
        movq    48(%rbp),  %r14             /* Y = D        */
        movq    32(%rbp),  %rdi             /* M = F        */
        movq    %r13, %rsi
        MTTILE

        /* ================= G = E * F =====================
           (ni x nj) * (nj x nl) -> (ni x nl)                */
        movq    -8(%rbp),  %rcx             /* rows = ni    */
        movq    -16(%rbp), %rbx             /* K    = nj    */
        movq    -32(%rbp), %r12
        shlq    $3, %r12                    /* stride = nl*8 */
        movq    -48(%rbp), %r13             /* X = E        */
        movq    32(%rbp),  %r14             /* Y = F        */
        movq    56(%rbp),  %rdi             /* M = G        */
        movq    %r13, %rsi
        MTTILE

        vzeroupper
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        movq    %rbp, %rsp
        popq    %rbp
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
