/*
 * void jacobi2d(long tsteps, long n, double *A, double *B);
 *
 * A and B are n x n double matrices in row-major order (element (i,j)
 * is at A[i*n+j] resp. B[i*n+j]).
 *
 * Each of the tsteps iterations performs:
 *
 *   B[i,j] = 0.2 * (A[i,j] + A[i,j-1] + A[i,j+1] + A[i-1,j] + A[i+1,j])
 *   A[i,j] = 0.2 * (B[i,j] + B[i,j-1] + B[i,j+1] + B[i-1,j] + B[i+1,j])
 *
 * for 1 <= i,j <= n-2.  Border rows/columns are never written.
 *
 * Implementation:
 *  - For fixed row i the triple "left | centre | right" of every interior
 *    column is one contiguous run of that row, so a sweep is a three row
 *    streaming loop (row i-1, i, i+1) written into row i of the other
 *    matrix.  All accesses stay inside their row, so no load/store ever
 *    crosses a row.
 *  - The two half sweeps are symmetric, so one loop body handles both by
 *    swapping the source/destination base pointers after each half sweep.
 *    Exactly 2*tsteps half sweeps are executed.
 *  - Vectorised AVX: 4 doubles per iteration, 2 doubles with AVX/128 for
 *    the tail and 1 scalar double for the last element.
 *  - Per element the operations are performed in exactly the order
 *    (((centre + left) + right) + up) + down) * 0.2, i.e. identical to
 *    the reference C evaluation, hence results are bit identical.
 *
 * Registers:
 *     r15 = 2*tsteps      r12 = n        rbx = n-2
 *     r13 = source base   r14 = dest base
 *     rdx = row stride    rax = rows left   rcx = columns left
 *     r9/r8/r10 = src (up/cur/down)          r11 = destination
 */

        .text
        .p2align 4
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        testq   %rdi, %rdi              /* tsteps <= 0 : return          */
        jle     .Ldone

        movq    %rdi, %r15
        addq    %r15, %r15              /* r15 = 2*tsteps half sweeps    */
        movq    %rsi, %r12              /* r12 = n                       */
        movq    %rdx, %r13              /* r13 = A (initial source)      */
        movq    %rcx, %r14              /* r14 = B (initial destination) */

        cmpq    $3, %r12
        jl      .Ldone                  /* interior would be empty       */

        movq    %r12, %rbx
        subq    $2, %rbx                /* rbx = n-2 = interior size     */

        vbroadcastsd .Lc02(%rip), %ymm15        /* ymm15 = 0.2 x 4       */

        .p2align 4
.Lsweep:                                /* one half sweep: r13 -> r14    */
        leaq    (,%r12,8), %rdx                 /* rdx = row stride      */
        leaq    8(%r13), %r9                    /* src row i-1, col 1    */
        leaq    8(%r13,%rdx), %r8               /* src row i  , col 1    */
        leaq    8(%r13,%rdx,2), %r10            /* src row i+1, col 1    */
        leaq    8(%r14,%rdx), %r11              /* dst row i  , col 1    */
        movq    %rbx, %rax                      /* rows left = n-2       */

.Lrow:
        movq    %rbx, %rcx                      /* columns left = n-2    */

        .p2align 4
.Lvec:
        cmpq    $4, %rcx
        jb      .Ltail2
        vmovupd (%r8), %ymm0            /* centre                        */
        vmovupd -8(%r8), %ymm1          /* left                          */
        vmovupd 8(%r8), %ymm2           /* right                         */
        vmovupd (%r9), %ymm3            /* up                            */
        vmovupd (%r10), %ymm4           /* down                          */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm0, %ymm0
        vaddpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r11)
        addq    $32, %r8
        addq    $32, %r9
        addq    $32, %r10
        addq    $32, %r11
        subq    $4, %rcx
        jmp     .Lvec

.Ltail2:                                /* tail: two elements per step   */
        cmpq    $2, %rcx
        jb      .Ltail1
        vmovupd (%r8), %xmm0
        vmovupd -8(%r8), %xmm1
        vmovupd 8(%r8), %xmm2
        vmovupd (%r9), %xmm3
        vmovupd (%r10), %xmm4
        vaddpd  %xmm1, %xmm0, %xmm0
        vaddpd  %xmm2, %xmm0, %xmm0
        vaddpd  %xmm3, %xmm0, %xmm0
        vaddpd  %xmm4, %xmm0, %xmm0
        vmulpd  %xmm15, %xmm0, %xmm0
        vmovupd %xmm0, (%r11)
        addq    $16, %r8
        addq    $16, %r9
        addq    $16, %r10
        addq    $16, %r11
        subq    $2, %rcx
.Ltail1:                                /* tail: last element            */
        testq   %rcx, %rcx
        jz      .Lnextrow
        vmovsd  (%r8), %xmm0
        vaddsd  -8(%r8), %xmm0, %xmm0
        vaddsd  8(%r8), %xmm0, %xmm0
        vaddsd  (%r9), %xmm0, %xmm0
        vaddsd  (%r10), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11)
        addq    $8, %r8
        addq    $8, %r9
        addq    $8, %r10
        addq    $8, %r11
.Lnextrow:
        /*
         * Pointers now sit at column n-1 of the current row (that is the
         * right border element); column 1 of the next row is 2 elements
         * further on, hence the constant 16 byte step.
         */
        addq    $16, %r8
        addq    $16, %r9
        addq    $16, %r10
        addq    $16, %r11
        decq    %rax
        jnz     .Lrow

        xchgq   %r13, %r14              /* swap source and destination   */
        decq    %r15
        jnz     .Lsweep

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .align 8
.Lc02:
        .quad   0x3FC999999999999A      /* 0.2 */

        .section .note.GNU-stack,"",@progbits
