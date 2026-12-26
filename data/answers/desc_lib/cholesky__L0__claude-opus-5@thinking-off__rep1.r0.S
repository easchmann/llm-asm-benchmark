/* cholesky.S — long cholesky(long n, double *A)
 *
 * System V AMD64: rdi = n, rsi = A, result in rax.
 *
 * Computes the in-place Cholesky factor (lower triangular, stored in the
 * lower triangle of A) exactly as the reference C code does, including the
 * order of floating-point operations, so results are bit-identical.
 *
 * Returns 0 on success, or j+1 for the first column j whose pivot is not
 * strictly positive (this also catches NaN pivots).
 */

        .text
        .globl  cholesky
        .type   cholesky, @function
        .p2align 4

cholesky:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r8               /* r8  = n                         */
        mov     %rsi, %r9               /* r9  = A                         */

        test    %r8, %r8
        jle     .Lok                    /* n < 1 : nothing to do           */

        lea     0(,%r8,8), %r10         /* r10 = n*8 = row stride in bytes */

        xor     %r11, %r11              /* r11 = j                         */
        mov     %r9,  %r12              /* r12 = &A[j*n]  (row j base)     */

/* ------------------------------------------------------------------ */
/*  Outer loop over columns j                                          */
/* ------------------------------------------------------------------ */
.Lcol_loop:
        /* ---- d = A[j*n+j] - sum_{k<j} A[j*n+k]^2 ------------------- */
        vmovsd  (%r12,%r11,8), %xmm0    /* d = A[j][j]                     */

        xor     %rax, %rax              /* k = 0                           */
        mov     %r11, %rcx              /* count = j                       */
        test    %rcx, %rcx
        jle     .Ldiag_done

        /* unroll by 4; single accumulator keeps the reference order */
        mov     %rcx, %rdx
        and     $-4, %rdx               /* rdx = j & ~3                    */
        test    %rdx, %rdx
        jle     .Ldiag_tail

.Ldiag_u4:
        vmovsd  (%r12,%rax,8), %xmm1
        vmovsd  8(%r12,%rax,8), %xmm2
        vmovsd  16(%r12,%rax,8), %xmm3
        vmovsd  24(%r12,%rax,8), %xmm4
        vmulsd  %xmm1, %xmm1, %xmm1
        vmulsd  %xmm2, %xmm2, %xmm2
        vmulsd  %xmm3, %xmm3, %xmm3
        vmulsd  %xmm4, %xmm4, %xmm4
        vsubsd  %xmm1, %xmm0, %xmm0
        vsubsd  %xmm2, %xmm0, %xmm0
        vsubsd  %xmm3, %xmm0, %xmm0
        vsubsd  %xmm4, %xmm0, %xmm0
        add     $4, %rax
        cmp     %rdx, %rax
        jl      .Ldiag_u4

.Ldiag_tail:
        cmp     %rcx, %rax
        jge     .Ldiag_done
.Ldiag_t1:
        vmovsd  (%r12,%rax,8), %xmm1
        vmulsd  %xmm1, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        add     $1, %rax
        cmp     %rcx, %rax
        jl      .Ldiag_t1

.Ldiag_done:
        /* ---- if (!(d > 0.0)) return j + 1; ------------------------- */
        vxorpd  %xmm5, %xmm5, %xmm5
        vcomisd %xmm5, %xmm0            /* sets CF/ZF; unordered -> CF=ZF=1 */
        jbe     .Lfail                  /* !(d > 0) , also catches NaN      */

        /* ---- d = sqrt(d); A[j][j] = d ------------------------------ */
        vsqrtsd %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, (%r12,%r11,8)    /* xmm0 = d (the pivot)            */

        /* ---- update the sub-diagonal entries of column j ------------ */
        lea     1(%r11), %r13           /* i = j + 1                       */
        cmp     %r8,  %r13
        jge     .Lnext_col

        mov     %r12, %r14
        add     %r10, %r14              /* r14 = &A[i*n] , i = j+1         */

.Lrow_loop:
        vmovsd  (%r14,%r11,8), %xmm1    /* s = A[i][j]                     */

        xor     %rax, %rax              /* k = 0                           */
        mov     %r11, %rcx              /* count = j                       */
        test    %rcx, %rcx
        jle     .Lrow_done

        mov     %rcx, %rdx
        and     $-4, %rdx
        test    %rdx, %rdx
        jle     .Lrow_tail

.Lrow_u4:
        vmovsd  (%r14,%rax,8),   %xmm2
        vmovsd  8(%r14,%rax,8),  %xmm3
        vmovsd  16(%r14,%rax,8), %xmm4
        vmovsd  24(%r14,%rax,8), %xmm5
        vmulsd  (%r12,%rax,8),   %xmm2, %xmm2
        vmulsd  8(%r12,%rax,8),  %xmm3, %xmm3
        vmulsd  16(%r12,%rax,8), %xmm4, %xmm4
        vmulsd  24(%r12,%rax,8), %xmm5, %xmm5
        vsubsd  %xmm2, %xmm1, %xmm1
        vsubsd  %xmm3, %xmm1, %xmm1
        vsubsd  %xmm4, %xmm1, %xmm1
        vsubsd  %xmm5, %xmm1, %xmm1
        add     $4, %rax
        cmp     %rdx, %rax
        jl      .Lrow_u4

.Lrow_tail:
        cmp     %rcx, %rax
        jge     .Lrow_done
.Lrow_t1:
        vmovsd  (%r14,%rax,8), %xmm2
        vmulsd  (%r12,%rax,8), %xmm2, %xmm2
        vsubsd  %xmm2, %xmm1, %xmm1
        add     $1, %rax
        cmp     %rcx, %rax
        jl      .Lrow_t1

.Lrow_done:
        vdivsd  %xmm0, %xmm1, %xmm1     /* s / d                           */
        vmovsd  %xmm1, (%r14,%r11,8)    /* A[i][j] = s / d                 */

        add     %r10, %r14              /* advance to next row             */
        add     $1,   %r13
        cmp     %r8,  %r13
        jl      .Lrow_loop

.Lnext_col:
        add     %r10, %r12              /* row j base += n*8               */
        add     $1,   %r11
        cmp     %r8,  %r11
        jl      .Lcol_loop

.Lok:
        xor     %eax, %eax
        jmp     .Lret

.Lfail:
        lea     1(%r11), %rax           /* return j + 1                    */

.Lret:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   cholesky, .-cholesky
        .section .note.GNU-stack,"",@progbits
