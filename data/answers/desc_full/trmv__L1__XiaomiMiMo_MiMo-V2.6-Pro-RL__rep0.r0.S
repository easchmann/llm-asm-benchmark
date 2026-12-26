        .text
        .globl  trmv
        .type   trmv, @function

/*
 * void trmv(long n, const double *L, const double *x, double *y);
 *
 *   rdi = n,  rsi = L (n*n doubles, row-major),  rdx = x,  rcx = y
 *
 *   y[i] = sum_{j=0..i} L[i*n + j] * x[j]
 *
 * Only SSE2 is used.  Every memory reference is done through MOVUPD/MOVSD
 * (which allow any alignment) and all packed arithmetic operates on
 * registers only, so L and x need no particular alignment.  Only caller
 * saved registers are used, so the routine is a leaf function and needs
 * no stack frame.
 *
 * Register use:
 *   r11 = 8*n (distance between two consecutive rows of L)
 *   rsi = pointer to the current row of L (advanced by r11 each row)
 *   rcx = pointer to y[i] (advanced by 8 each row)
 *   rdx = base of x (kept for the whole function)
 *   r8  = length of the current row = i+1
 *   r9  = number of rows still to process
 *   rdi/r10/rax = inner loop pointers and remaining count
 */
trmv:
        lea     (,%rdi,8), %r11         /* r11 = row stride in bytes       */
        mov     %rdi, %r9               /* rows left                       */
        mov     $1, %r8                 /* current row length = i+1        */

        .p2align 4
.Lrow:
        mov     %r8,  %rax              /* elements left in this row       */
        mov     %rsi, %rdi              /* &L[i*n]                         */
        mov     %rdx, %r10              /* &x[0]                           */
        xorps   %xmm2, %xmm2            /* accumulator A                   */
        xorps   %xmm3, %xmm3            /* accumulator B                   */

        cmp     $4, %rax
        jb      .Lpairs

        /* ----------------------------------------------------------
         * main loop: 4 products per iteration, two per accumulator,
         * handling the alignment of a row start (8 bytes at most).
         * ---------------------------------------------------------- */
        .p2align 4
.Lvec4:
        movupd   (%rdi), %xmm0          /* L[k],   L[k+1]                  */
        movupd  16(%rdi), %xmm1         /* L[k+2], L[k+3]                  */
        movupd   (%r10), %xmm4          /* x[k],   x[k+1]                  */
        movupd  16(%r10), %xmm5         /* x[k+2], x[k+3]                  */
        mulpd   %xmm4, %xmm0
        mulpd   %xmm5, %xmm1
        addpd   %xmm0, %xmm2
        addpd   %xmm1, %xmm3
        add     $32, %rdi
        add     $32, %r10
        sub     $4, %rax
        cmp     $4, %rax
        jae     .Lvec4

.Lpairs:
        cmp     $2, %rax
        jb      .Lsingle
        movupd  (%rdi), %xmm0
        movupd  (%r10), %xmm4
        mulpd   %xmm4, %xmm0
        addpd   %xmm0, %xmm2
        add     $16, %rdi
        add     $16, %r10
        sub     $2, %rax

.Lsingle:
        test    %rax, %rax
        jz      .Lreduce
        movsd   (%rdi), %xmm0
        movsd   (%r10), %xmm4
        mulsd   %xmm4, %xmm0
        addsd   %xmm0, %xmm2

        /* horizontal reduction of the accumulators                       */
.Lreduce:
        addpd   %xmm3, %xmm2            /* merge the two accumulators      */
        movhlps %xmm2, %xmm1            /* xmm1[0] = xmm2[1]               */
        addsd   %xmm1, %xmm2            /* xmm2[0] = complete row sum      */
        movsd   %xmm2, (%rcx)           /* y[i] = sum                      */

        add     $8, %rcx                /* next element of y               */
        add     %r11, %rsi              /* next row of L                   */
        inc     %r8                     /* the next row is one longer      */
        dec     %r9
        jnz     .Lrow

        ret

        .size   trmv, .-trmv
        .section .note.GNU-stack,"",@progbits
