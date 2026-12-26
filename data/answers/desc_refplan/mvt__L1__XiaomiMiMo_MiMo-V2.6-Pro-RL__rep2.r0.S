/*
 * void mvt(long n, double *x1, double *x2,
 *           const double *y_1, const double *y_2, const double *A);
 *
 * Game plan
 *   rdi = n             rsi = x1        rdx = x2
 *   rcx = y_1           r8  = y_2       r9  = pointer to current row of A
 *   r10 = row index i   r11 = column index j      rax = n & -4
 *
 *   A is walked once, row by row.  For every row i the dot product with y_1 is
 *   built in ymm2 (4 lanes, tail handled scalarly) while x2[j] += A[i][j]*y_2[i]
 *   is done in the same loops with y_2[i] broadcast in ymm3.  At the end of the
 *   row the four lanes are reduced and x1[i] += sum is done.
 *
 *   Only caller-saved registers are used, the stack is untouched (no calls),
 *   all memory accesses are unaligned (vmovupd / vmovsd).
 */

        .text
        .globl  mvt
        .type   mvt, @function
mvt:
        movq    %rdi, %rax
        andq    $-4, %rax               /* rax = n & -4: fully vectorised columns */
        xorl    %r10d, %r10d            /* i = 0 */

.Lrow:
        vxorpd      %ymm2, %ymm2, %ymm2              /* clear dot product acc.  */
        vbroadcastsd (%r8,%r10,8), %ymm3              /* ymm3 = y_2[i]          */
        xorl        %r11d, %r11d                      /* j = 0                  */

        /* ---- vector part: 4 columns per step ------------------------- */
.Lvec:
        cmpq        %rax, %r11
        jae         .Lvec_done
        vmovupd     (%r9,%r11,8), %ymm4               /* A[i][j..j+3]          */
        vmulpd      (%rcx,%r11,8), %ymm4, %ymm5       /* * y_1[j..j+3]         */
        vaddpd      %ymm5, %ymm2, %ymm2               /* accumulate x1 term    */
        vmulpd      %ymm3, %ymm4, %ymm5               /* A * y_2[i]            */
        vaddpd      (%rdx,%r11,8), %ymm5, %ymm5       /* x2[j..j+3] += ...     */
        vmovupd     %ymm5, (%rdx,%r11,8)
        addq        $4, %r11
        jmp         .Lvec

        /* ---- horizontal reduction of the 4 lanes -------------------- */
.Lvec_done:
        vextractf128 $1, %ymm2, %xmm5                 /* [c, d]                */
        vaddpd       %xmm5, %xmm2, %xmm2               /* [a+c, b+d]            */
        vpermilpd    $1, %xmm2, %xmm5                  /* [b+d, a+c]            */
        vaddsd       %xmm5, %xmm2, %xmm2               /* a+b+c+d in xmm2       */

        /* ---- scalar tail: j = n&-3 .. n-1 ---------------------------- */
.Lscalar:
        cmpq       %rdi, %r11
        jae        .Lscalar_done
        vmovsd     (%r9,%r11,8), %xmm4                 /* A[i][j]              */
        vmulsd     (%rcx,%r11,8), %xmm4, %xmm5         /* * y_1[j]             */
        vaddsd     %xmm5, %xmm2, %xmm2                 /* dot term             */
        vmulsd     %xmm3, %xmm4, %xmm5                 /* A[i][j] * y_2[i]     */
        vaddsd     (%rdx,%r11,8), %xmm5, %xmm5         /* x2[j] += ...         */
        vmovsd     %xmm5, (%rdx,%r11,8)
        addq       $1, %r11
        jmp        .Lscalar

        /* ---- finish the row ----------------------------------------- */
.Lscalar_done:
        vaddsd     (%rsi,%r10,8), %xmm2, %xmm2         /* x1[i] += sum         */
        vmovsd     %xmm2, (%rsi,%r10,8)

        addq       $1, %r10
        leaq       (%r9,%rdi,8), %r9                   /* next row of A        */
        cmpq       %rdi, %r10
        jb         .Lrow

        vzeroupper
        ret

        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
