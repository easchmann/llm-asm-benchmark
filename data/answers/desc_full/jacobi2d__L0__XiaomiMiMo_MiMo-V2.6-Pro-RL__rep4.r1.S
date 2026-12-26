/*
 * void jacobi2d(long tsteps, long n, double *A, double *B);
 *
 *   A[i][j] = E[i*n + j]      (row major, E = A or B)
 *
 *   for t = 0 .. tsteps-1
 *     for i = 1 .. n-2, j = 1 .. n-2
 *        B[i*n+j] = 0.2*(A[i*n+j] + A[i*n+j-1] + A[i*n+j+1]
 *                        + A[(i+1)*n+j] + A[(i-1)*n+j]);
 *     for i = 1 .. n-2, j = 1 .. n-2
 *        A[i*n+j] = 0.2*(B[i*n+j] + B[i*n+j-1] + B[i*n+j+1]
 *                        + B[(i+1)*n+j] + B[(i-1)*n+j]);
 *
 * System V x86-64:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Only SSE2 (128 bit, 2 doubles / iteration) is used, no calls.
 * The five terms are summed in exactly the order of the C expression
 * (center, left, right, down, up) and then multiplied by 0.2, so the
 * result is bit identical to the scalar C code.
 *
 * Registers:
 *   rdi  : tsteps left
 *   rsi  : n                       (used only for setup)
 *   r8   : n-2  (= # interior rows and columns)
 *   r11  : row stride in bytes (n*8)
 *   r12  : source base S   (A, then B, alternating per sweep)
 *   r13  : destination base D (B, then A)
 *   r14  : sweep counter inside a time step (2 -> 1)
 *   r9   : "up"    row i-1 pointer (column base)
 *   rbx  : "center" row i   pointer (column base)
 *   r10  : "down"  row i+1  pointer (column base)
 *   rbp  : destination row i pointer (column base)
 *   rcx  : rows left,  rax : columns left
 *   xmm7 : (0.2, 0.2)
 */

        .text

        .p2align 4,,15
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14

        cmp     $1, %rdi                /* tsteps < 1 -> nothing to do */
        jl      .Lexit
        cmp     $3, %rsi                /* n < 3      -> nothing to do */
        jl      .Lexit

        mov     %rsi, %r11
        shl     $3, %r11                /* r11 = n*8 (row stride)      */
        lea     -2(%rsi), %r8           /* r8  = n-2                   */

        movsd   .LC0(%rip), %xmm7
        unpcklpd %xmm7, %xmm7           /* xmm7 = (0.2, 0.2)           */

        mov     %rdx, %r12              /* source      = A             */
        mov     %rcx, %r13              /* destination = B             */

.Ltstep:
        mov     $2, %r14                /* two sweeps per time step    */

/* ------------------------------------------------------------------
 * one sweep:  D[i,j] = 0.2*(S[i,j] + S[i,j-1] + S[i,j+1]
 *                           + S[i+1,j] + S[i-1,j])
 * for i = 1..n-2, j = 1..n-2.     S = (%r12),  D = (%r13)
 * ------------------------------------------------------------------ */
.Lsweep:
        mov     %r12, %r9               /* u = &S[0][0]  (up   row)    */
        lea     (%r12,%r11), %rbx       /* c = &S[1][0]  (center row)  */
        lea     (%rbx,%r11), %r10       /* d = &S[2][0]  (down  row)   */
        lea     (%r13,%r11), %rbp       /* o = &D[1][0]  (output row)  */

        mov     %r8, %rcx               /* rows left = n-2             */

.Lrow:
        mov     %r8, %rax               /* columns left = n-2          */

.Lcol:
        cmp     $2, %rax                /* fewer than 2 columns left?  */
        jb      .Lcoltail               /* -> handle remainder         */

        /* -------- two columns (j, j+1) at once ------------------ */
        movupd  8(%rbx), %xmm0          /* center : j,      j+1        */
        movupd  (%rbx), %xmm1           /* left   : j-1,    j          */
        movupd  16(%rbx), %xmm2         /* right  : j+1,    j+2        */
        movupd  8(%r10), %xmm3          /* down   : (i+1,j),(i+1,j+1)  */
        movupd  8(%r9), %xmm4           /* up     : (i-1,j),(i-1,j+1)  */
        addpd   %xmm1, %xmm0            /* center + left               */
        addpd   %xmm2, %xmm0            /* + right                     */
        addpd   %xmm3, %xmm0            /* + down                      */
        addpd   %xmm4, %xmm0            /* + up                        */
        mulpd   %xmm7, %xmm0            /* * 0.2                       */
        movupd  %xmm0, 8(%rbp)          /* store into D[i][j],D[i][j+1]*/

        add     $16, %rbx
        add     $16, %r9
        add     $16, %r10
        add     $16, %rbp
        sub     $2, %rax
        jmp     .Lcol

/* -------- 0 or 1 scalar column left (after the pair loop) -------- */
.Lcoltail:
        test    %rax, %rax
        jz      .Lrownext

        movsd   8(%rbx), %xmm0          /* center j                    */
        addsd   (%rbx), %xmm0           /* left                        */
        addsd   16(%rbx), %xmm0         /* right                       */
        addsd   8(%r10), %xmm0          /* down                        */
        addsd   8(%r9), %xmm0           /* up                          */
        mulsd   %xmm7, %xmm0
        movsd   %xmm0, 8(%rbp)

.Lrownext:
        add     %r11, %rbx              /* next row of the sweep ...   */
        add     %r11, %r9
        add     %r11, %r10
        add     %r11, %rbp
        dec     %rcx
        jnz     .Lrow

        xchg    %r12, %r13              /* second sweep: swap S and D  */
        dec     %r14
        jnz     .Lsweep

        dec     %rdi
        jnz     .Ltstep

.Lexit:
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   jacobi2d, .-jacobi2d

        .section        .rodata
        .align  8
.LC0:
        .double 0.2

        .section        .note.GNU-stack,"",@progbits
