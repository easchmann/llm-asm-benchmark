/*
 *  long cholesky(long n, double *A);
 *
 *  A is an n x n symmetric matrix stored row-major (element (i,j) is
 *  A[i*n+j]).  Only elements with i >= j are read.  On success the
 *  entries with i >= j are replaced by L_ij (A = L L^T) and 0 is
 *  returned.  Otherwise k+1 is returned, where k is the smallest index
 *  for which the leading (k+1)x(k+1) submatrix is not positive definite.
 *
 *  System V AMD64 ABI, GNU assembler, AT&T syntax, SSE2/AVX only.
 */

        .text

/* -----------------------------------------------------------------
 *  SQSUM  len, ptr
 *      xmm15 = sum_{i=0}^{len-1} ptr[i]^2
 *  clobbers: rcx, r8, ymm0-ymm11, xmm15
 * ----------------------------------------------------------------- */
        .macro  SQSUM   len, ptr
        vxorpd  %ymm8,  %ymm8,  %ymm8
        vxorpd  %ymm9,  %ymm9,  %ymm9
        vxorpd  %ymm10, %ymm10, %ymm10
        vxorpd  %ymm11, %ymm11, %ymm11
        movq    \len, %rcx
        xorl    %r8d, %r8d
        cmpq    $16, %rcx
        jb      1f
0:
        vmovupd (\ptr,%r8), %ymm0
        vmovupd 32(\ptr,%r8), %ymm1
        vmovupd 64(\ptr,%r8), %ymm2
        vmovupd 96(\ptr,%r8), %ymm3
        vmulpd  %ymm0, %ymm0, %ymm0
        vaddpd  %ymm8, %ymm0, %ymm8
        vmulpd  %ymm1, %ymm1, %ymm1
        vaddpd  %ymm9, %ymm1, %ymm9
        vmulpd  %ymm2, %ymm2, %ymm2
        vaddpd  %ymm10, %ymm2, %ymm10
        vmulpd  %ymm3, %ymm3, %ymm3
        vaddpd  %ymm11, %ymm3, %ymm11
        addq    $128, %r8
        subq    $16, %rcx
        cmpq    $16, %rcx
        jae     0b
1:
        cmpq    $8, %rcx
        jb      2f
        vmovupd (\ptr,%r8), %ymm0
        vmovupd 32(\ptr,%r8), %ymm1
        vmulpd  %ymm0, %ymm0, %ymm0
        vaddpd  %ymm8, %ymm0, %ymm8
        vmulpd  %ymm1, %ymm1, %ymm1
        vaddpd  %ymm9, %ymm1, %ymm9
        addq    $64, %r8
        subq    $8, %rcx
2:
        cmpq    $4, %rcx
        jb      3f
        vmovupd (\ptr,%r8), %ymm0
        vmulpd  %ymm0, %ymm0, %ymm0
        vaddpd  %ymm8, %ymm0, %ymm8
        addq    $32, %r8
        subq    $4, %rcx
3:
        testq   %rcx, %rcx
        jz      4f
5:
        movsd   (\ptr,%r8), %xmm0
        mulsd   %xmm0, %xmm0
        addsd   %xmm0, %xmm8
        addq    $8, %r8
        decq    %rcx
        jnz     5b
4:
        vaddpd  %ymm9,  %ymm8,  %ymm8
        vaddpd  %ymm11, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm8, %ymm8
        vextractf128 $1, %ymm8, %xmm9
        vaddpd  %xmm9, %xmm8, %xmm8
        vshufpd $1, %xmm8, %xmm8, %xmm9
        vaddsd  %xmm9, %xmm8, %xmm15
        .endm

/* -----------------------------------------------------------------
 *  DOTPROD  len, pa, pb
 *      xmm15 = sum_{i=0}^{len-1} pa[i]*pb[i]
 *  clobbers: rcx, r8, ymm0-ymm11, xmm15
 * ----------------------------------------------------------------- */
        .macro  DOTPROD  len, pa, pb
        vxorpd  %ymm8,  %ymm8,  %ymm8
        vxorpd  %ymm9,  %ymm9,  %ymm9
        vxorpd  %ymm10, %ymm10, %ymm10
        vxorpd  %ymm11, %ymm11, %ymm11
        movq    \len, %rcx
        xorl    %r8d, %r8d
        cmpq    $16, %rcx
        jb      1f
0:
        vmovupd (\pa,%r8), %ymm0
        vmovupd (\pb,%r8), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm8, %ymm0, %ymm8
        vmovupd 32(\pa,%r8), %ymm2
        vmovupd 32(\pb,%r8), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm9, %ymm2, %ymm9
        vmovupd 64(\pa,%r8), %ymm4
        vmovupd 64(\pb,%r8), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm10, %ymm4, %ymm10
        vmovupd 96(\pa,%r8), %ymm6
        vmovupd 96(\pb,%r8), %ymm7
        vmulpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm11, %ymm6, %ymm11
        addq    $128, %r8
        subq    $16, %rcx
        cmpq    $16, %rcx
        jae     0b
1:
        cmpq    $8, %rcx
        jb      2f
        vmovupd (\pa,%r8), %ymm0
        vmovupd (\pb,%r8), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm8, %ymm0, %ymm8
        vmovupd 32(\pa,%r8), %ymm2
        vmovupd 32(\pb,%r8), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm9, %ymm2, %ymm9
        addq    $64, %r8
        subq    $8, %rcx
2:
        cmpq    $4, %rcx
        jb      3f
        vmovupd (\pa,%r8), %ymm0
        vmovupd (\pb,%r8), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm8, %ymm0, %ymm8
        addq    $32, %r8
        subq    $4, %rcx
3:
        testq   %rcx, %rcx
        jz      4f
5:
        movsd   (\pa,%r8), %xmm0
        mulsd   (\pb,%r8), %xmm0
        addsd   %xmm0, %xmm8
        addq    $8, %r8
        decq    %rcx
        jnz     5b
4:
        vaddpd  %ymm9,  %ymm8,  %ymm8
        vaddpd  %ymm11, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm8, %ymm8
        vextractf128 $1, %ymm8, %xmm9
        vaddpd  %xmm9, %xmm8, %xmm8
        vshufpd $1, %xmm8, %xmm8, %xmm9
        vaddsd  %xmm9, %xmm8, %xmm15
        .endm

/* ----------------------------------------------------------------- */
        .p2align 4
        .globl  cholesky
        .type   cholesky, @function
cholesky:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbx              /* rbx = n                       */
        movq    %rsi, %r15              /* r15 = A (row 0)               */
        xorl    %eax, %eax              /* default return value = 0      */
        testq   %rbx, %rbx
        jle     .Lreturn                /* nothing to do for n <= 0      */

        movq    %rbx, %r14
        shlq    $3, %r14                /* r14 = row stride in bytes     */

        xorq    %r12, %r12              /* r12 = k (column index)        */
        movq    %r15, %r13              /* r13 = &A[k][0]                */

        .p2align 4
.Lnext_k:
        /* ---- d = A[k][k] - sum_{p<k} A[k][p]^2 ---- */
        SQSUM   %r12, %r13
        movsd   (%r13,%r12,8), %xmm13   /* A[k][k]                       */
        subsd   %xmm15, %xmm13
        vxorpd  %xmm14, %xmm14, %xmm14
        ucomisd %xmm14, %xmm13
        jbe     .Lbad                   /* d <= 0 or d is NaN            */

        /* ---- L[k][k] = sqrt(d) ---- */
        vsqrtsd %xmm13, %xmm13, %xmm12
        movsd   %xmm12, (%r13,%r12,8)
        /* xmm12 = L[k][k] kept for the division below                   */

        /* ---- update the rows below ---- */
        movq    %rbx, %r10
        subq    %r12, %r10
        decq    %r10                    /* rows left : n - k - 1         */
        jle     .Lk_inc
        leaq    (%r13,%r14), %r11       /* r11 = &A[k+1][0]              */

        .p2align 4
.Lnext_i:
        DOTPROD %r12, %r11, %r13        /* sum_{p<k} A[i][p]*A[k][p]     */
        movsd   (%r11,%r12,8), %xmm13   /* A[i][k]                       */
        subsd   %xmm15, %xmm13
        divsd   %xmm12, %xmm13          /* / L[k][k]                     */
        movsd   %xmm13, (%r11,%r12,8)
        addq    %r14, %r11              /* next row                      */
        decq    %r10
        jnz     .Lnext_i

.Lk_inc:
        addq    %r14, %r13              /* &A[k+1][0]                    */
        incq    %r12
        cmpq    %rbx, %r12
        jl      .Lnext_k

        xorl    %eax, %eax              /* success                       */
        jmp     .Lreturn

.Lbad:
        leaq    1(%r12), %rax           /* return k+1                    */

.Lreturn:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   cholesky, .-cholesky

        .section .note.GNU-stack,"",@progbits
