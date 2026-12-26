/* heat3d(tsteps, n, A, B)  -- x86-64, System V ABI, GNU assembler (AT&T).
 *
 * A,B are n*n*n arrays, row-major with k fastest (element (i,j,k) lives at
 * (i*n + j)*n + k).  For every interior point:
 *      B[i][j][k] = A[i][j][k] + 0.125*( A[i-1][j][k] + A[i+1][j][k]
 *                                       + A[i][j-1][k] + A[i][j+1][k]
 *                                       + A[i][j][k-1] + A[i][j][k+1]
 *                                       - 6*A[i][j][k] )
 * and vice versa (B -> A).  Boundaries are never written.
 *
 * Equivalent exact form used here:   out = 0.125 * (sum6 + 2*center).
 *
 * Registers during the sweeps:
 *   r15 =  8*n      (row stride)        r14 = -8*n
 *   r13 =  8*n*n    (plane stride)      r12 = -8*n*n
 *   rbp = dst - src (bytes)             rbx = &src[i][j][k]
 *   r8  = n-2       rsi = (n-2)/4 (vector groups)   rcx = (n-2)%4 (tail)
 *   rdi = remaining tsteps, rax = sweep counter, rdx = current source base
 */

        .text
        .p2align 4
        .globl  heat3d
        .type   heat3d, @function

heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
        testq   %rdi, %rdi
        jle     .Lexit
        leaq    -2(%rsi), %r8            /* r8 = n-2  (interior span) */
        testq   %r8, %r8
        jle     .Lexit

        subq    %rdx, %rcx               /* delta = B - A (bytes) */
        movq    %rcx, %rbp

        leaq    (,%rsi,8), %r15          /* 8*n   */
        imulq   %rsi, %rsi               /* n*n   */
        leaq    (,%rsi,8), %r13          /* 8*n*n */
        movq    %r15, %r14
        negq    %r14                     /* -8*n   */
        movq    %r13, %r12
        negq    %r12                     /* -8*n*n */

        movq    %r8, %rsi
        shrq    $2, %rsi                 /* 4-wide groups per row */
        movq    %r8, %rcx
        andq    $3, %rcx                 /* tail elements per row */

        vbroadcastsd .LC0(%rip), %ymm9  /* 0.125 */

.Ltsteps:
        movl    $2, %eax                 /* A->B sweep, then B->A sweep */
.Lsweep:
        /* rbx = &src[1][1][1] */
        movq    %rdx, %rbx
        leaq    8(%rbx,%r13), %rbx
        addq    %r15, %rbx

        movq    %r8, %r9                 /* i = 1 .. n-2 */
.Li:
        movq    %r8, %r10                /* j = 1 .. n-2 */
.Lj:
        movq    %rsi, %r11
        testq   %r11, %r11
        jz      .Ltail

        .p2align 4
.Lv:
        vmovupd   (%rbx),     %ymm0      /* center               */
        vmovupd -8(%rbx),     %ymm1      /* k-1                  */
        vmovupd  8(%rbx),     %ymm2      /* k+1                  */
        vmovupd (%rbx,%r14),  %ymm3      /* j-1                  */
        vmovupd (%rbx,%r15),  %ymm4      /* j+1                  */
        vmovupd (%rbx,%r12),  %ymm5      /* i-1                  */
        vmovupd (%rbx,%r13),  %ymm6      /* i+1                  */
        vaddpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm6, %ymm5, %ymm5
        vaddpd  %ymm3, %ymm1, %ymm1
        vaddpd  %ymm5, %ymm1, %ymm1      /* sum of 6 neighbours  */
        vaddpd  %ymm0, %ymm0, %ymm0      /* 2*center             */
        vaddpd  %ymm0, %ymm1, %ymm1      /* sum6 + 2*center      */
        vmulpd  %ymm9, %ymm1, %ymm1      /* * 0.125              */
        vmovupd %ymm1, (%rbx,%rbp)       /* dst[i][j][k]         */
        addq    $32, %rbx
        decq    %r11
        jnz     .Lv

.Ltail:
        movq    %rcx, %r11
        testq   %r11, %r11
        jz      .Lnextj
.Ls:
        vmovsd  -8(%rbx),     %xmm1
        vmovsd   8(%rbx),     %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        vmovsd  (%rbx,%r14),  %xmm3
        vmovsd  (%rbx,%r15),  %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vmovsd  (%rbx,%r12),  %xmm5
        vmovsd  (%rbx,%r13),  %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vaddsd  %xmm3, %xmm1, %xmm1
        vaddsd  %xmm5, %xmm1, %xmm1
        vmovsd  (%rbx),       %xmm0
        vaddsd  %xmm0, %xmm0, %xmm0
        vaddsd  %xmm0, %xmm1, %xmm1
        vmulsd  %xmm9, %xmm1, %xmm1
        vmovsd  %xmm1, (%rbx,%rbp)
        addq    $8, %rbx
        decq    %r11
        jnz     .Ls

.Lnextj:
        addq    $16, %rbx                /* -> (i, j+1, 1)       */
        decq    %r10
        jnz     .Lj
        leaq    (%rbx,%r15,2), %rbx      /* -> (i+1, 1, 1)       */
        decq    %r9
        jnz     .Li

        /* finish sweep: swap source/destination (base += delta, delta = -delta) */
        addq    %rbp, %rdx
        negq    %rbp
        decl    %eax
        jnz     .Lsweep

        decq    %rdi
        jnz     .Ltsteps

.Lexit:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .align 32
.LC0:
        .quad   0x3fc0000000000000       /* 0.125 */
