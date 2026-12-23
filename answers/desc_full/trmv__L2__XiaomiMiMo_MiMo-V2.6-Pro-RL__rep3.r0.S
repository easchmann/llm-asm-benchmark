/*
 * void trmv(long n, const double *L, const double *x, double *y);
 *
 *   y[i] = sum_{j=0..i} L[i*n + j] * x[j],   i = 0 .. n-1
 *          (L stored row-major, lower triangle incl. diagonal)
 *
 * System V AMD64:  rdi = n, rsi = L, rdx = x, rcx = y
 *
 * Uses SSE2/AVX/AVX2 only.  Leaf function, does not call anything.
 */

        .text
        .globl  trmv
        .type   trmv, @function
        .p2align 4
trmv:
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12          /* r12 = n                                     */
        movq    %rsi, %r13          /* r13 = &L[i*n] (row pointer)                  */
        movq    %rdx, %r15          /* r15 = x                                      */
        movq    %rcx, %r14          /* r14 = &y[i] (output pointer)                 */
        shlq    $3, %rdi            /* rdi = 8*n = distance between row starts      */
        movl    $1, %eax            /* rax = m = i+1 = elements in the current row  */

        testq   %r12, %r12
        jz      .Ldone

        .p2align 4
.Lrow:
        /* ----  y[i] = dot(L[i,n .. i], x[0 .. i-1])  ---------------------- */
        vxorpd  %ymm2, %ymm2, %ymm2        /* 4-wide accumulator 0           */
        vxorpd  %ymm3, %ymm3, %ymm3        /* 4-wide accumulator 1           */

        movq    %r13, %r8                   /* p = &L[i][0]                   */
        movq    %r15, %r9                   /* q = x                          */
        movq    %rax, %r10                  /* k = m elements left            */

        cmpq    $8, %r10
        jb      .Llt8

        .p2align 4
.Lvec8:
        vmovupd (%r8),      %ymm0           /* L[i][j .. j+3]                 */
        vmovupd (%r9),      %ymm1           /* x[j .. j+3]                    */
        vmulpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm2, %ymm2
        vmovupd 32(%r8),    %ymm0           /* L[i][j+4 .. j+7]               */
        vmovupd 32(%r9),    %ymm1           /* x[j+4 .. j+7]                  */
        vmulpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm3, %ymm3
        addq    $64, %r8
        addq    $64, %r9
        subq    $8, %r10
        cmpq    $8, %r10
        jae     .Lvec8

.Llt8:
        cmpq    $4, %r10
        jb      .Ltail
        vmovupd (%r8),      %ymm0
        vmovupd (%r9),      %ymm1
        vmulpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm2, %ymm2
        addq    $32, %r8
        addq    $32, %r9
        subq    $4, %r10

.Ltail:
        vxorpd  %xmm7, %xmm7, %xmm7         /* scalar tail accumulator        */
        testq   %r10, %r10
        jz      .Lreduce
.Lscalar:
        vmovsd  (%r8),      %xmm0
        vmovsd  (%r9),      %xmm1
        vmulsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm0, %xmm7, %xmm7
        addq    $8, %r8
        addq    $8, %r9
        decq    %r10
        jnz     .Lscalar

.Lreduce:
        vaddpd          %ymm3, %ymm2, %ymm2 /* (a0..a3) + (b0..b3)            */
        vextractf128    $1, %ymm2, %xmm0    /* high 2 doubles                 */
        vaddpd          %xmm0, %xmm2, %xmm2 /* two 2-wide partials            */
        vunpckhpd       %xmm2, %xmm2, %xmm0 /* extract the second partial     */
        vaddsd          %xmm0, %xmm2, %xmm2 /* sum of the 8 vector elements   */
        vaddsd          %xmm7, %xmm2, %xmm2 /* plus the scalar tail           */
        vmovsd          %xmm2, (%r14)       /* y[i] = ...                     */

        /* ---- advance to the next row ------------------------------------- */
        addq    %rdi, %r13                  /* L row pointer += 8*n           */
        addq    $8, %r14                    /* y pointer  += 1                */
        incq    %rax                        /* m = i+2                        */
        cmpq    %r12, %rax
        jbe     .Lrow

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        ret
        .size   trmv, .-trmv

        .section        .note.GNU-stack,"",@progbits
