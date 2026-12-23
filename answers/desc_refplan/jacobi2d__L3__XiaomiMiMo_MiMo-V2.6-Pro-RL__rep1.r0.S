/*
 * void jacobi2d(long tsteps, long n, double *A, double *B);
 *
 * A and B are n x n row-major matrices (element (i,j) at index i*n + j).
 * Every tstep:  B[i,j] = 0.2*(A[i,j] + A[i-1,j] + A[i+1,j] + A[i,j-1] + A[i,j+1])
 * then the same from B back into A, for 1 <= i,j <= n-2.  Borders stay fixed.
 *
 * System V AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B.
 * The work is done as 2*tsteps half-steps (source -> destination), swapping
 * source and destination after each one.
 */

        .text
        .p2align 4
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        pushq   %rbx
        pushq   %r12

        /* one half-step = one sweep of the stencil; 2 halves per tstep */
        addq    %rdi, %rdi              /* rdi = 2 * tsteps half-steps      */
        jz      .Ldone                  /* (defensive: tsteps == 0)         */

        vbroadcastsd .LC0(%rip), %ymm15 /* ymm15 = {0.2, 0.2, 0.2, 0.2}     */

        /* rdi = remaining half-steps, rsi = n
         * rdx = source matrix, rcx = destination matrix
         * r10 = source row i, rbx = source row i-1, r12 = source row i+1
         * r11 = destination row i, r8 = i+1 (row loop), r9 = j (column)    */

.Lhalf:
        movq    %rdx, %rbx              /* rbx = source row 0 (i-1)         */
        leaq    (%rdx,%rsi,8), %r10     /* r10 = source row 1 (i)           */
        leaq    (%r10,%rsi,8), %r12     /* r12 = source row 2 (i+1)         */
        leaq    (%rcx,%rsi,8), %r11     /* r11 = destination row 1          */
        movq    $2, %r8                 /* r8 = i + 1, stop when r8 == n    */

.Lrows:
        cmpq    %rsi, %r8               /* i + 1 == n  <=>  i == n-1        */
        je      .LhalfEnd

        /* end of the vectorised part of this row: 1 + ((n-2) & -4) */
        leaq    -2(%rsi), %rax
        andq    $-4, %rax
        incq    %rax

        movq    $1, %r9                 /* j = 1                            */
        cmpq    %rax, %r9
        jge     .LscalarSetup

        .p2align 4
.Lvector:
        vmovupd (%r10,%r9,8), %ymm1     /* centre                           */
        vmovupd -8(%r10,%r9,8), %ymm2   /* left                             */
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd 8(%r10,%r9,8), %ymm2    /* right                            */
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd (%rbx,%r9,8), %ymm2     /* up                               */
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd (%r12,%r9,8), %ymm2     /* down                             */
        vaddpd  %ymm2, %ymm1, %ymm1
        vmulpd  %ymm15, %ymm1, %ymm1
        vmovupd %ymm1, (%r11,%r9,8)
        addq    $4, %r9
        cmpq    %rax, %r9
        jl      .Lvector

.LscalarSetup:
        leaq    -1(%rsi), %rax          /* scalar loop end: n-1             */
        cmpq    %rax, %r9
        jge     .LrowEnd

        .p2align 4
.Lscalar:
        vmovsd  (%r10,%r9,8), %xmm0     /* centre                           */
        vmovsd  -8(%r10,%r9,8), %xmm1   /* left                             */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  8(%r10,%r9,8), %xmm1    /* right                            */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%rbx,%r9,8), %xmm1     /* up                               */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%r12,%r9,8), %xmm1     /* down                             */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11,%r9,8)
        incq    %r9
        cmpq    %rax, %r9
        jl      .Lscalar

.LrowEnd:
        leaq    (%rbx,%rsi,8), %rbx     /* advance all four row pointers    */
        leaq    (%r10,%rsi,8), %r10     /* by one row (8*n bytes)           */
        leaq    (%r12,%rsi,8), %r12
        leaq    (%r11,%rsi,8), %r11
        incq    %r8
        jmp     .Lrows

.LhalfEnd:
        xchg    %rdx, %rcx              /* source <-> destination           */
        decq    %rdi
        jnz     .Lhalf

.Ldone:
        vzeroupper
        popq    %r12
        popq    %rbx
        ret
        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .align  32
.LC0:
        .double 0.2

        .section .note.GNU-stack,"",@progbits
