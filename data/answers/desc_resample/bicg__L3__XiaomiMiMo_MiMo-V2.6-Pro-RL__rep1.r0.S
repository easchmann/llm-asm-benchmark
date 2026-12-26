/*=====================================================================
 *  void bicg(long m, long n, const double *A, double *s, double *q,
 *            const double *p, const double *r);
 *
 *  A : n x m matrix, row-major   (element (i,j) is A[i*m + j])
 *  s : length m   (output)   s[j] = sum_i A[i*m + j] * r[i]      (= A^T*r)
 *  q : length n   (output)   q[i] = sum_j A[i*m + j] * p[j]      (= A*p)
 *  p : length m   (input)     r : length n (input)
 *
 *  System V AMD64 ABI:
 *    rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
 *
 *  Algorithm: walk the matrix sequentially row by row.  For one row we
 *  fuse both reductions:
 *      acc  += row[j] * p[j]      -> q[i]
 *      s[j] += row[j] * r[i]
 *  so every matrix element is loaded exactly once.
 *
 *  Vectorisation: AVX (256-bit) handles 4 doubles at a time, with SSE
 *  sized (128-bit) and scalar clean-up for the tail of each row.
 *  Only SSE2/AVX instructions are used (no AVX-512, no FMA), and no
 *  other function is called.
 *=====================================================================*/

        .text
        .p2align 4
        .globl  bicg
        .type   bicg, @function
bicg:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* register assignment ---------------------------------------- */
        movq    %rdi, %rbx              /* rbx = m                    */
        movq    %rsi, %rbp              /* rbp = n  (row counter)     */
        movq    %rdx, %r12              /* r12 = A  (current row)     */
        movq    %rcx, %r14              /* r14 = s  (base)            */
        movq    %r8,  %rsi              /* rsi = q  (advancing)       */
        movq    %r9,  %r13              /* r13 = p  (base)            */
        movq    56(%rsp), %r15          /* r15 = r  (advancing)       */

        /*----------------------------------------------------------------
         *  1) s[0..m-1] = 0.0
         *----------------------------------------------------------------/
        movq    %r14, %rdi
        movq    %rbx, %rcx
        vxorpd  %ymm0, %ymm0, %ymm0
        cmpq    $4, %rcx
        jb      .Lzero2
.Lzero4:
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     .Lzero4
.Lzero2:
        cmpq    $2, %rcx
        jb      .Lzero1
        vmovupd %xmm0, (%rdi)
        addq    $16, %rdi
        subq    $2, %rcx
.Lzero1:
        cmpq    $1, %rcx
        jb      .Lrows
        vmovsd  %xmm0, (%rdi)

        /*----------------------------------------------------------------
         *  2) main loop over the n rows of A
         *----------------------------------------------------------------/
.Lrows:
.Lrow:
        vbroadcastsd (%r15), %ymm5      /* ymm5 = [r[i]] * 4          */

        vxorpd  %ymm0, %ymm0, %ymm0     /* dot accumulators           */
        vxorpd  %ymm1, %ymm1, %ymm1

        movq    %r12, %rdi              /* ptr into row of A          */
        movq    %r13, %rcx              /* ptr into p                 */
        movq    %r14, %rdx              /* ptr into s                 */
        movq    %rbx, %r8               /* elements still to do       */

        /* ---- 8 elements per iteration ------------------------------ */
        cmpq    $8, %r8
        jb      .Lm4
.Lbody8:
        vmovupd   (%rdi), %ymm3         /* A[j .. j+3]                */
        vmovupd   32(%rdi), %ymm2       /* A[j+4 .. j+7]              */

        vmulpd    (%rcx), %ymm3, %ymm4  /* * p[j .. j+3]              */
        vmulpd    32(%rcx), %ymm2, %ymm6
        vaddpd    %ymm4, %ymm0, %ymm0
        vaddpd    %ymm6, %ymm1, %ymm1

        vmulpd    %ymm5, %ymm3, %ymm4   /* * r[i]                     */
        vmulpd    %ymm5, %ymm2, %ymm6
        vaddpd    (%rdx), %ymm4, %ymm4  /* s[j .. j+3] += ...         */
        vaddpd    32(%rdx), %ymm6, %ymm6
        vmovupd   %ymm4, (%rdx)
        vmovupd   %ymm6, 32(%rdx)

        addq      $64, %rdi
        addq      $64, %rcx
        addq      $64, %rdx
        subq      $8, %r8
        cmpq      $8, %r8
        jae       .Lbody8

        /* ---- 4 elements ------------------------------------------- */
.Lm4:
        cmpq      $4, %r8
        jb        .Lm2
        vmovupd   (%rdi), %ymm3
        vmulpd    (%rcx), %ymm3, %ymm4
        vaddpd    %ymm4, %ymm0, %ymm0
        vmulpd    %ymm5, %ymm3, %ymm4
        vaddpd    (%rdx), %ymm4, %ymm4
        vmovupd   %ymm4, (%rdx)
        addq      $32, %rdi
        addq      $32, %rcx
        addq      $32, %rdx
        subq      $4, %r8

        /* ---- 2 elements ------------------------------------------- */
.Lm2:
        cmpq      $2, %r8
        jb        .Lm1
        vmovupd   (%rdi), %xmm3
        vmulpd    (%rcx), %xmm3, %xmm4
        vaddpd    %xmm4, %xmm0, %xmm0
        vmulpd    %xmm5, %xmm3, %xmm4
        vaddpd    (%rdx), %xmm4, %xmm4
        vmovupd   %xmm4, (%rdx)
        addq      $16, %rdi
        addq      $16, %rcx
        addq      $16, %rdx
        subq      $2, %r8

        /* ---- 1 element -------------------------------------------- */
.Lm1:
        cmpq      $1, %r8
        jb        .Lreduce
        vmovsd    (%rdi), %xmm3
        vmulsd    (%rcx), %xmm3, %xmm4
        vaddsd    %xmm4, %xmm0, %xmm0
        vmulsd    %xmm5, %xmm3, %xmm4
        vaddsd    (%rdx), %xmm4, %xmm4
        vmovsd    %xmm4, (%rdx)

        /* ---- horizontal reduction of the dot product -> q[i] ------- */
.Lreduce:
        vaddpd    %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd    %xmm1, %xmm0, %xmm0    /* lanes 0+2 , 1+3           */
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd    %xmm1, %xmm0, %xmm0    /* final sum                */
        vmovsd    %xmm0, (%rsi)          /* q[i] = sum               */

        /* ---- advance to the next row ------------------------------- */
        addq      $8, %rsi               /* q++                       */
        leaq      (%r12,%rbx,8), %r12    /* A += m (doubles)          */
        addq      $8, %r15               /* r++                       */
        subq      $1, %rbp
        jnz       .Lrow

        vzeroupper
        popq      %r15
        popq      %r14
        popq      %r13
        popq      %r12
        popq      %rbp
        popq      %rbx
        ret

        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
