/*
 *  void syrk(long n, long m, double alpha, double beta,
 *            double *C, const double *A);
 *
 *  System V AMD64 ABI:  rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
 *
 *  C is n x n, A is n x m, both row-major.  Only the lower triangle of C
 *  (column j <= i) is updated; all other entries of C are left untouched.
 *
 *      for (i = 0; i < n; i++) {
 *          for (j = 0; j <= i; j++)  C[i,j] *= beta;
 *          for (k = 0; k < m; k++)
 *              for (j = 0; j <= i; j++)
 *                  C[i,j] += alpha * A[i,k] * A[j,k];
 *      }
 *
 *  The loop nest is kept exactly in this order so that every C[i,j] sees
 *  its beta scaling first and then m rounded updates in increasing k,
 *  each of the form  C = C + (alpha*A[i,k]) * A[j,k].  Therefore the
 *  result is bit-identical to the C reference (no re-grouping of the
 *  k-sum).  SIMD is used along j, the contiguous dimension of C:
 *    - 4 consecutive C elements come from one unaligned vmovupd;
 *    - the matching 4 A elements lie in 4 different rows of A and are
 *      gathered with 4 scalar double loads into one ymm register.
 *  Only AVX1 (and plain integer) instructions are used: vmovupd, vmulpd,
 *  vaddpd, vmovsd, vmulsd, vaddsd, vmovddup, vunpcklpd, vinsertf128.
 *  No function is called, nothing outside the lower triangle is touched.
 *
 *  Register map:
 *    r15 = n                 r10 = strideC = 8*n
 *    r14 = m                 r11 = strideA = 8*m
 *    r13 = C base            r12 = 3*strideA
 *    rbx = A base            xmm0 = alpha, xmm1 = beta, ymm2 = [beta]*4
 *    rax = i                 rbp = len = i+1   (number of j's of row i)
 *    rdi = &C[i,0]           rsi = &A[i,0]
 *    rcx = k, r8 = &A[j0,k] block base, r9 = running &C[i,j], rdx = counters
 */

        .text
        .globl  syrk
        .type   syrk, @function
        .p2align 4,,15
syrk:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        pushq   %rbp

        movq    %rdi, %r15              /* n  */
        movq    %rsi, %r14              /* m  */
        movq    %rdx, %r13              /* C  */
        movq    %rcx, %rbx              /* A  */

        movq    %r15, %r10
        shlq    $3, %r10                /* strideC = 8*n              */
        movq    %r14, %r11
        shlq    $3, %r11                /* strideA = 8*m              */
        leaq    (%r11,%r11,2), %r12     /* 3*strideA                  */

        /* ymm2 = [beta,beta,beta,beta] */
        vmovddup %xmm1, %xmm2
        vinsertf128 $1, %xmm2, %ymm2, %ymm2

        testq   %r15, %r15
        jle     .Lret
        movq    %r13, %rdi              /* crow = &C[0,0]             */
        movq    %rbx, %rsi              /* arow = &A[0,0]             */
        xorl    %eax, %eax              /* i = 0                      */

        .p2align 4
.Lrow:
        leaq    1(%rax), %rbp           /* len = i+1 entries of row i */

        /* ---------------- PHASE A : C[i,0..i] *= beta ---------------- */
        movq    %rdi, %r9
        movq    %rbp, %rdx
        andq    $-4, %rdx               /* jvec = len & ~3            */
        je      .Lpa_tail               /* len < 4 -> only scalar     */
.Lpa_vec:
        vmovupd (%r9), %ymm6
        vmulpd  %ymm2, %ymm6, %ymm6
        vmovupd %ymm6, (%r9)
        addq    $32, %r9
        subq    $4, %rdx
        jne     .Lpa_vec
.Lpa_tail:
        movq    %rbp, %rdx
        andq    $3, %rdx                /* tail = 0..3 elements       */
        je      .Lpa_end
.Lpa_s:
        vmovsd  (%r9), %xmm6
        vmulsd  %xmm1, %xmm6, %xmm6     /* beta * C[i,j]              */
        vmovsd  %xmm6, (%r9)
        addq    $8, %r9
        decq    %rdx
        jne     .Lpa_s
.Lpa_end:

        /* ---------------- PHASE B : rank-1 updates over k ------------- */
        xorl    %ecx, %ecx              /* k = 0                      */
        testq   %r14, %r14
        je      .Lrow_next

        .p2align 4
.Lk:
        vmovsd  (%rsi,%rcx,8), %xmm6    /* A[i,k]                     */
        vmulsd  %xmm0, %xmm6, %xmm6     /* s = alpha * A[i,k]         */
        vmovddup %xmm6, %xmm6
        vinsertf128 $1, %xmm6, %ymm6, %ymm6    /* ymm6 = [s,s,s,s]    */

        leaq    (%rbx,%rcx,8), %r8      /* p0 = &A[0,k]               */
        movq    %rdi, %r9               /* cptr = &C[i,0]             */
        movq    %rbp, %rdx
        andq    $-4, %rdx
        je      .Lbj_tail
.Lbj_vec:
        /* ymm7 = A[j0,k], A[j0+1,k], A[j0+2,k], A[j0+3,k]            */
        vmovsd  (%r8), %xmm7
        vmovsd  (%r8,%r11), %xmm3
        vmovsd  (%r8,%r11,2), %xmm4
        vmovsd  (%r8,%r12), %xmm5
        vunpcklpd %xmm3, %xmm7, %xmm7
        vunpcklpd %xmm5, %xmm4, %xmm4
        vinsertf128 $1, %xmm4, %ymm7, %ymm7

        vmulpd  %ymm6, %ymm7, %ymm7     /* s * A[j,k] per lane        */
        vaddpd  (%r9), %ymm7, %ymm7     /* + C[i,j]                   */
        vmovupd %ymm7, (%r9)
        addq    $32, %r9
        leaq    (%r8,%r11,4), %r8       /* next 4 rows of A           */
        subq    $4, %rdx
        jne     .Lbj_vec
.Lbj_tail:
        movq    %rbp, %rdx
        andq    $3, %rdx                /* tail 0..3 elements         */
        je      .Lk_next
.Lbj_s:
        vmovsd  (%r8), %xmm7            /* A[j,k]                     */
        vmulsd  %xmm6, %xmm7, %xmm7     /* s * A[j,k]                 */
        vmovsd  (%r9), %xmm3
        vaddsd  %xmm7, %xmm3, %xmm3     /* + C[i,j]                   */
        vmovsd  %xmm3, (%r9)
        addq    %r11, %r8               /* next row of A (strideA)    */
        addq    $8, %r9                 /* next column of C           */
        decq    %rdx
        jne     .Lbj_s
.Lk_next:
        incq    %rcx
        cmpq    %r14, %rcx
        jb      .Lk

.Lrow_next:
        addq    %r10, %rdi              /* next row of C              */
        addq    %r11, %rsi              /* next row of A              */
        incq    %rax
        cmpq    %r15, %rax
        jb      .Lrow

.Lret:
        vzeroupper
        popq    %rbp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
