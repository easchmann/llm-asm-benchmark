/*
 * void jacobi2d(long tsteps, long n, double *A, double *B);
 *
 * System V x86-64:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * for (t = 0; t < tsteps; t++) {
 *     B <- stencil(A)     (interior 1 <= i,j <= n-2)
 *     A <- stencil(B)
 * }
 *
 * stencil:  E[i*n+j] = 0.2*(S[i*n+j] + S[i*n+j-1] + S[i*n+j+1]
 *                           + S[(i+1)*n+j] + S[(i-1)*n+j])
 *
 * The five terms are added in exactly the order of the C expression
 * (center, left, right, down, up) in IEEE double, so the result is bit
 * identical to the scalar C code.
 *
 * Registers
 *   rdi  : time steps left         r8  : n-2  (interior rows/cols)
 *   r11  : row stride (n*8 bytes)  r12 : source matrix      S
 *   r13 : destination matrix D    r14 : sweeps left in this time step
 *   r9   : &S[i-1][0] (up)         rbx : &S[i][0]   (center row)
 *   r10  : &S[i+1][0] (down)       rbp : &D[i][0]   (output row)
 *   rcx  : rows left               rdx : columns left
 *   rax  : byte offset of column j-1 *inside* the current row
 *          (0 at the beginning of every row, +16 per 2 columns)
 *   xmm7 : (0.2, 0.2)
 *
 * NOTE (bug fix): the column pointers are relative to the row pointers,
 * and the column offset (rax) is recomputed to zero at the start of each
 * row.  Rows simply advance by one stride per iteration.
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

        /* xmm7 = (0.2, 0.2), uses a bit-exact constant */
        movsd   .LC0(%rip), %xmm7
        unpcklpd %xmm7, %xmm7

        mov     %rdx, %r12              /* source      = A             */
        mov     %rcx, %r13              /* destination = B             */

.Ltstep:
        mov     $2, %r14                /* two sweeps per time step    */

/* ------------------------------------------------------------------
 * one sweep:  D[i,j] = 0.2*(S[i,j] + S[i,j-1] + S[i,j+1]
 *                           + S[i+1,j] + S[i-1,j])
 *             for i = 1..n-2, j = 1..n-2
 * ------------------------------------------------------------------ */
.Lsweep:
        /* row pointers for the first interior row i = 1 */
        mov     %r12, %r9               /* up     = &S[0][0]           */
        lea     (%r12,%r11), %rbx       /* center = &S[1][0]           */
        lea     (%rbx,%r11), %r10       /* down   = &S[2][0]           */
        lea     (%r13,%r11), %rbp       /* out    = &D[1][0]           */

        mov     %r8, %rcx               /* rows left = n-2             */

.Lrow:
        xor     %eax, %eax              /* column offset = 0 (j = 1)   */
        mov     %r8, %rdx               /* columns left = n-2          */

/* -------------- 4 columns (j .. j+3) per iteration ---------------- */
.Lcol4:
        cmp     $4, %rdx
        jb      .Lcol2

        movupd  8(%rbx,%rax), %xmm0     /* center : j,     j+1         */
        movupd  (%rbx,%rax), %xmm1      /* left   : j-1,   j           */
        movupd  16(%rbx,%rax), %xmm2    /* right  : j+1,   j+2         */
        movupd  8(%r10,%rax), %xmm3     /* down                        */
        movupd  8(%r9,%rax), %xmm4      /* up                          */
        addpd   %xmm1, %xmm0
        addpd   %xmm2, %xmm0
        addpd   %xmm3, %xmm0
        addpd   %xmm4, %xmm0
        mulpd   %xmm7, %xmm0
        movupd  %xmm0, 8(%rbp,%rax)     /* store j, j+1                */

        movupd  24(%rbx,%rax), %xmm5    /* center : j+2,   j+3         */
        movupd  16(%rbx,%rax), %xmm6    /* left   : j+1,   j+2         */
        movupd  32(%rbx,%rax), %xmm1    /* right  : j+3,   j+4         */
        movupd  24(%r10,%rax), %xmm2    /* down                        */
        movupd  24(%r9,%rax), %xmm3     /* up                          */
        addpd   %xmm6, %xmm5
        addpd   %xmm1, %xmm5
        addpd   %xmm2, %xmm5
        addpd   %xmm3, %xmm5
        mulpd   %xmm7, %xmm5
        movupd  %xmm5, 24(%rbp,%rax)    /* store j+2, j+3              */

        add     $32, %rax
        sub     $4, %rdx
        jmp     .Lcol4

/* -------------- 2 columns (j, j+1) -------------------------------- */
.Lcol2:
        cmp     $2, %rdx
        jb      .Lcol1

        movupd  8(%rbx,%rax), %xmm0     /* center : j,     j+1         */
        movupd  (%rbx,%rax), %xmm1      /* left   : j-1,   j           */
        movupd  16(%rbx,%rax), %xmm2    /* right  : j+1,   j+2         */
        movupd  8(%r10,%rax), %xmm3     /* down                        */
        movupd  8(%r9,%rax), %xmm4      /* up                          */
        addpd   %xmm1, %xmm0
        addpd   %xmm2, %xmm0
        addpd   %xmm3, %xmm0
        addpd   %xmm4, %xmm0
        mulpd   %xmm7, %xmm0
        movupd  %xmm0, 8(%rbp,%rax)

        add     $16, %rax
        sub     $2, %rdx
        jmp     .Lcol2

/* -------------- one last column (when n-2 is odd) ----------------- */
.Lcol1:
        test    %rdx, %rdx
        jz      .Lrownext

        movsd   8(%rbx,%rax), %xmm0     /* center j                    */
        addsd   (%rbx,%rax), %xmm0      /* left                        */
        addsd   16(%rbx,%rax), %xmm0    /* right                       */
        addsd   8(%r10,%rax), %xmm0     /* down                        */
        addsd   8(%r9,%rax), %xmm0      /* up                          */
        mulsd   %xmm7, %xmm0
        movsd   %xmm0, 8(%rbp,%rax)

.Lrownext:
        /* next row: move all row pointers one row down */
        add     %r11, %rbx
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
        .quad   0x3FC999999999999A      /* double 0.2, bit exact       */

        .section        .note.GNU-stack,"",@progbits
