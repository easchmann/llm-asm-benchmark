/*
 * jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * A, B are n x n row-major double matrices; element (i,j) is at index i*n + j.
 * Each timestep:
 *   interior of B := 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j])
 *   interior of A := same computed from B
 * Border rows/columns of both matrices are never written.
 *
 * x86-64, System V AMD64 ABI, GNU as (AT&T syntax), SSE2/AVX only, no calls.
 */

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
        testq   %rdi, %rdi
        jle     .Lret
        cmpq    $3, %rsi
        jl      .Lret

        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rsi, %rbx
        shlq    $3, %rbx                 /* rbx = 8*n                     */
        negq    %rbx
        movq    %rbx, %r11               /* r11 = -8*n  (row i-1)         */
        negq    %rbx                     /* rbx = +8*n  (row i+1)         */
        leaq    -2(%rsi), %r15           /* r15 = n-2 interior extent     */
        movq    %rdx, %r8                /* r8  = source base  (A)        */
        movq    %rcx, %r9                /* r9  = destination base (B)    */

        /* 0.2 broadcast in three widths */
        vmovupd .LC0(%rip), %ymm6        /* 4 x 0.2                       */
        vmovupd .LC0(%rip), %xmm7        /* 2 x 0.2                       */
        vmovsd  .LC0(%rip), %xmm8        /* 1 x 0.2                       */

        .p2align 4
.Ltstep:
        movl    $2, %ecx                 /* two half-sweeps per timestep  */

        .p2align 4
.Lhalf:                                  /* r8 = src, r9 = dst            */
        leaq    8(%r8,%rbx), %r12        /* r12 = &src[1][1]              */
        leaq    8(%r9,%rbx), %r13        /* r13 = &dst[1][1]              */
        movq    %r15, %r14               /* rows: n-2                     */

        .p2align 4
.Lrow:                                   /* one interior row              */
        movq    %r15, %rax
        shrq    $2, %rax                 /* q = (n-2)/4 vector chunks     */
        testq   %rax, %rax
        je      .Ltails

        .p2align 4
.Lvec:                                   /* 4 columns per iteration       */
        vmovupd -8(%r12), %ymm1          /* left   src[i][j-1 .. j+2]     */
        vmovupd (%r12), %ymm2            /* centre src[i][j   .. j+3]     */
        vmovupd 8(%r12), %ymm3           /* right  src[i][j+1 .. j+4]     */
        vmovupd (%r12,%r11,1), %ymm4     /* up     src[i-1][j .. j+3]     */
        vmovupd (%r12,%rbx,1), %ymm5     /* down   src[i+1][j .. j+3]     */
        vaddpd  %ymm1, %ymm2, %ymm0
        vaddpd  %ymm3, %ymm0, %ymm0
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm0, %ymm0
        vmulpd  %ymm6, %ymm0, %ymm0      /* * 0.2                         */
        vmovupd %ymm0, (%r13)
        addq    $32, %r12
        addq    $32, %r13
        decq    %rax
        jne     .Lvec

.Ltails:
        movq    %r15, %rax
        andq    $3, %rax                 /* r = (n-2) & 3, 0..3           */
        cmpq    $2, %rax
        jb      .Ltail1                  /* 0 or 1 column left            */

        /* two-column SSE2/AVX step */
        vmovupd -8(%r12), %xmm1
        vmovupd (%r12), %xmm2
        vmovupd 8(%r12), %xmm3
        vmovupd (%r12,%r11,1), %xmm4
        vmovupd (%r12,%rbx,1), %xmm5
        vaddpd  %xmm1, %xmm2, %xmm0
        vaddpd  %xmm3, %xmm0, %xmm0
        vaddpd  %xmm4, %xmm0, %xmm0
        vaddpd  %xmm5, %xmm0, %xmm0
        vmulpd  %xmm7, %xmm0, %xmm0
        vmovupd %xmm0, (%r13)
        addq    $16, %r12
        addq    $16, %r13
        subq    $2, %rax

.Ltail1:
        testq   %rax, %rax
        jz      .Lrowend

        /* single-column scalar step */
        vmovsd  -8(%r12), %xmm1
        vmovsd  (%r12), %xmm2
        vmovsd  8(%r12), %xmm3
        vmovsd  (%r12,%r11,1), %xmm4
        vmovsd  (%r12,%rbx,1), %xmm5
        vaddsd  %xmm1, %xmm2, %xmm0
        vaddsd  %xmm3, %xmm0, %xmm0
        vaddsd  %xmm4, %xmm0, %xmm0
        vaddsd  %xmm5, %xmm0, %xmm0
        vmulsd  %xmm8, %xmm0, %xmm0
        vmovsd  %xmm0, (%r13)
        addq    $8, %r12                 /* advance over the 1 column     */
        addq    $8, %r13

.Lrowend:                                /* next row: we moved 8*(n-2),   */
        addq    $16, %r12                /* correction 8*n-8*(n-2) = 16   */
        addq    $16, %r13
        decq    %r14
        jne     .Lrow

        xchgq   %r8, %r9                 /* next half: src/dst swapped    */
        decl    %ecx
        jne     .Lhalf

        decq    %rdi
        jne     .Ltstep

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
.Lret:
        ret

        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .align  32
.LC0:
        .quad   0x3FC999999999999A       /* 0.2 */
        .quad   0x3FC999999999999A
        .quad   0x3FC999999999999A
        .quad   0x3FC999999999999A

        .section .note.GNU-stack,"",@progbits
