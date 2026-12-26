/*
 * jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * GNU assembler, AT&T syntax, x86-64 System V.
 * Uses AVX/AVX2 (no AVX-512). No external calls.
 *
 * Each timestep does two half-sweeps:
 *   B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j])
 *   A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i-1][j] + B[i+1][j])
 * for 1 <= i, j <= n-2. Borders are never written.
 */

        .section .rodata
        .align 8
.LC0:
        .double 0.2

        .text
        .globl  jacobi2d
        .p2align 4
jacobi2d:
        /* Save callee-saved registers used below. */
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        /* m = n - 2 (interior rows/columns) */
        lea     -2(%rsi), %rbp
        /* r10 = row stride in bytes = 8*n */
        mov     %rsi, %r10
        shl     $3, %r10

        /* ymm0 = 0.2 broadcast, xmm6 = 0.2 scalar (for the tail) */
        vmovsd  .LC0(%rip), %xmm6
        vbroadcastsd %xmm6, %ymm0

/* ------------------------------------------------------------------
 * Outer timestep loop.
 * rdi = tsteps counter
 * ------------------------------------------------------------------ */
.Ltime:
        /* First half-sweep: source = A (rdx), destination = B (rcx).
           Second half-sweep is reached by swapping r12/r13. */
        mov     %rdx, %r12
        mov     %rcx, %r13
        mov     $2, %rsi

/* ------------------------------------------------------------------
 * Half-sweep loop (twice per timestep).
 * r12 = source base, r13 = destination base
 * ------------------------------------------------------------------ */
.Lhalf:
        /* i runs from 1 to m inclusive */
        mov     $1, %r15

.Lrow:
        /* Row pointers:
           r14 = source element (i, 1)
           r11 = destination element (i, 1)
           r8  = source element (i-1, 1)   (up row)
           r9  = source element (i+1, 1)   (down row) */
        mov     %r15, %rax
        imul    %r10, %rax              /* rax = i * stride */
        lea     8(%r12,%rax), %r14
        lea     8(%r13,%rax), %r11
        lea     (%r14,%r10), %r9        /* down = (i+1) row  */
        sub     %r10, %rax              /* rax = (i-1) * stride */
        lea     8(%r12,%rax), %r8       /* up   = (i-1) row  */

        /* Vector part: nv = m >> 2 iterations of 4 doubles. */
        mov     %rbp, %rax
        shr     $2, %rax
        je      .Ltail

.Lvec:
        vmovupd (%r14), %ymm1           /* center:  j .. j+3        */
        vmovupd -8(%r14), %ymm2         /* left:    j-1 .. j+2      */
        vmovupd 8(%r14), %ymm3          /* right:   j+1 .. j+4      */
        vmovupd (%r8), %ymm4            /* up:      row i-1         */
        vmovupd (%r9), %ymm5            /* down:    row i+1         */
        vaddpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm3, %ymm1, %ymm1
        vaddpd  %ymm4, %ymm1, %ymm1
        vaddpd  %ymm5, %ymm1, %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1     /* * 0.2 */
        vmovupd %ymm1, (%r11)
        add     $32, %r14
        add     $32, %r11
        add     $32, %r8
        add     $32, %r9
        dec     %rax
        jne     .Lvec

/* Scalar tail: m & 3 elements. rax is free after the vector loop. */
.Ltail:
        mov     %rbp, %rax
        and     $3, %rax
        je      .Lrowdone

.Lsca:
        movsd   (%r14), %xmm1
        movsd   -8(%r14), %xmm2
        movsd   8(%r14), %xmm3
        movsd   (%r8), %xmm4
        movsd   (%r9), %xmm5
        addsd   %xmm2, %xmm1
        addsd   %xmm3, %xmm1
        addsd   %xmm4, %xmm1
        addsd   %xmm5, %xmm1
        mulsd   %xmm6, %xmm1
        movsd   %xmm1, (%r11)
        add     $8, %r14
        add     $8, %r11
        add     $8, %r8
        add     $8, %r9
        dec     %rax
        jne     .Lsca

.Lrowdone:
        inc     %r15
        cmp     %rbp, %r15
        jle     .Lrow

        /* Swap source and destination for the second half-sweep. */
        xchg    %r12, %r13
        dec     %rsi
        jne     .Lhalf

        dec     %rdi
        jne     .Ltime

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        ret
