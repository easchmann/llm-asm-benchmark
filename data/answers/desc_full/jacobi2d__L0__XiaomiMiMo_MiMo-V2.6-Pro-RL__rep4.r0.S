/*
 * jacobi2d(long tsteps, long n, double *A, double *B);
 *
 *   A, B : n x n matrices, row major  ->  element (i,j) = base[i*n + j]
 *
 *   for t in 0..tsteps-1:
 *     for i,j = 1 .. n-2:
 *       B[i*n+j] = 0.2*(A[i*n+j] + A[i*n+j-1] + A[i*n+j+1]
 *                       + A[(i+1)*n+j] + A[(i-1)*n+j]);
 *     for i,j = 1 .. n-2:
 *       A[i*n+j] = 0.2*(B[i*n+j] + B[i*n+j-1] + B[i*n+j+1]
 *                       + B[(i+1)*n+j] + B[(i-1)*n+j]);
 *
 * x86-64 System V: rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * SSE2, 128-bit lanes, unaligned loads/stores, no calls.
 * Per element the five adds are performed in exactly the order of the
 * C expression (center,left,right,down,up) and then multiplied by 0.2,
 * so the result is bit identical to the scalar C code.
 *
 * Register use (preserved across the whole function):
 *   rdi : tsteps counter
 *   r8  : n-2            (number of interior rows and columns)
 *   r11 : n*8            (row stride in bytes)
 *   rdx : A,  rcx : B
 * Per sweep:
 *   rbx  : source row i-1 ("up")
 *   r12  : source row i   ("center")
 *   r13  : source row i+1 ("down")
 *   r14  : destination row i
 *   r15  : rows left,  rax : vector chunks left,  r9 : column byte offset
 *   xmm5 : (0.2, 0.2) constant, xmm0 : accumulator
 */

        .text

/* ------------------------------------------------------------------
 * jac_sweep S, D
 *   D[i*n+j] = 0.2*(S[i,j]+S[i,j-1]+S[i,j+1]+S[i+1,j]+S[i-1,j])
 * for i = 1..n-2, j = 1..n-2.  S and D are register names.
 * ------------------------------------------------------------------ */
        .macro  jac_sweep S, D

        mov             \S, %rbx            /* u = source row i-1       */
        lea             (\S, %r11), %r12    /* c = source row i         */
        lea             (\S, %r11, 2), %r13 /* d = source row i+1       */
        lea             (\D, %r11), %r14    /* o = dest row i           */
        mov             %r8, %r15           /* rows remaining = n-2     */

.Lrow\@:
        mov             %r8, %rax
        shr             $1, %rax            /* # of 16 byte vector chunks */
        xor             %r9, %r9            /* column byte offset       */
        test            %rax, %rax
        jz              .Ltail\@

.Lvec\@:                                  /* handles columns j, j+1     */
        movupd          8(%r12,%r9), %xmm0  /* c[j],  c[j+1]  (center)  */
        addpd           (%r12,%r9), %xmm0   /* +        (left)          */
        addpd           16(%r12,%r9), %xmm0 /* +        (right)         */
        addpd           8(%r13,%r9), %xmm0  /* +        (down)          */
        addpd           8(%rbx,%r9), %xmm0  /* +        (up)            */
        mulpd           %xmm5, %xmm0
        movupd          %xmm0, 8(%r14,%r9)  /* store row i of dest      */
        add             $16, %r9
        dec             %rax
        jnz             .Lvec\@

.Ltail\@:                                 /* one odd column left?       */
        test            $1, %r8b
        jz              .Lnext\@

        movsd           8(%r12,%r9), %xmm0  /* center                   */
        addsd           (%r12,%r9), %xmm0   /* left                     */
        addsd           16(%r12,%r9), %xmm0 /* right                    */
        addsd           8(%r13,%r9), %xmm0  /* down                     */
        addsd           8(%rbx,%r9), %xmm0  /* up                       */
        mulsd           %xmm5, %xmm0
        movsd           %xmm0, 8(%r14,%r9)

.Lnext\@:
        add             %r11, %rbx          /* next row ...             */
        add             %r11, %r12
        add             %r11, %r13
        add             %r11, %r14
        dec             %r15
        jnz             .Lrow\@

        .endm
/* ------------------------------------------------------------------ */

        .p2align 4,,15
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        test            %rdi, %rdi          /* tsteps <= 0 -> return    */
        jle             .Ldone
        cmp             $2, %rsi            /* n < 3    -> return       */
        jle             .Ldone

        push            %rbx
        push            %r12
        push            %r13
        push            %r14
        push            %r15

        mov             %rsi, %r11
        shl             $3, %r11            /* r11 = n*8 (row stride)   */
        lea             -2(%rsi), %r8       /* r8  = n-2                */

        movsd           .LC0(%rip), %xmm5   /* xmm5 = (0.2, 0.2)        */
        unpcklpd        %xmm5, %xmm5

.Ltstep:
        jac_sweep       %rdx, %rcx          /* write B from A           */
        jac_sweep       %rcx, %rdx          /* write A from B           */
        dec             %rdi
        jnz             .Ltstep

        pop             %r15
        pop             %r14
        pop             %r13
        pop             %r12
        pop             %rbx
.Ldone:
        ret
        .size   jacobi2d, .-jacobi2d

        .section        .rodata
        .align  8
.LC0:
        .double 0.2

        .section        .note.GNU-stack,"",@progbits
