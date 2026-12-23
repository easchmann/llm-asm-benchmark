/*
 * heat3d.s  --  x86-64, GNU assembler (AT&T), System V AMD64 ABI
 *
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Layout: A(i,j,k) is at index (i*n + j)*n + k   (k is the fastest index).
 *
 * A sweep (src -> dst) writes only the interior points:
 *
 *   dst(i,j,k) = src(i,j,k)
 *              + 0.125 * ( src(i,j,k-1) - 2*src(i,j,k) + src(i,j,k+1)
 *                        + src(i,j-1,k) - 2*src(i,j,k) + src(i,j+1,k)
 *                        + src(i-1,j,k) - 2*src(i,j,k) + src(i+1,j,k) )
 *
 * heat3d performs tsteps iterations, each consisting of an A->B sweep and
 * then a B->A sweep, i.e. 2*tsteps sweeps alternating between the two
 * buffers.  Boundary elements are never written.
 */

        .text
        .p2align 4,,15
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        /* trivial cases: nothing to do */
        cmpq    $1, %rdi
        jl      .Lret
        cmpq    $3, %rsi
        jl      .Lret

        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rsi, %r12              /* r12 = n                          */
        leaq    -2(%rsi), %r13          /* r13 = n-2       (# inner lines)  */
        leaq    (%rdi,%rdi), %r15       /* r15 = 2*tsteps   (# sweeps)      */

        /* ---- strides, in bytes ---- */
        movq    %rsi, %rax
        imulq   %rsi, %rax              /* n*n                              */
        movq    %rax, %r9
        shlq    $3, %r9                 /* r9  =  8*n*n   (i+1 plane)       */
        movq    %rsi, %r11
        shlq    $3, %r11                /* r11 =  8*n     (j+1 row)         */
        movq    %r9, %r8
        negq    %r8                     /* r8  = -8*n*n   (i-1 plane)       */
        movq    %r11, %r10
        negq    %r10                    /* r10 = -8*n     (j-1 row)         */

        movq    %rdx, %rdi              /* rdi = buffer 1 (src first)       */
        movq    %rcx, %rsi              /* rsi = buffer 2 (dst first)       */

        /* load 0.125 into every lane (only 8 bytes are read!) */
        vbroadcastsd .LC0(%rip), %ymm10

        .p2align 4
.Lsweep:
        /* byte offset of element (1,1,1) = 8*(n*n + n + 1) */
        leaq    8(%r9,%r11), %rdx
        leaq    (%rdi,%rdx), %rbx       /* rbx = &src(1,1,1)                */
        leaq    (%rsi,%rdx), %rbp       /* rbp = &dst(1,1,1)                */

        movq    %r13, %r14              /* i counter = n-2                  */
.Li:
        movq    %r13, %rax              /* j counter = n-2                  */
.Lj:
        movq    %r13, %rdx              /* k counter = n-2                  */
        movq    %rdx, %rcx
        andq    $3, %rcx                /* scalar tail length (0..3)        */
        shrq    $2, %rdx                /* number of 4-wide vector groups   */
        testq   %rdx, %rdx
        je      .Lk_tail

        .p2align 4
.Lk_vec:
        vmovupd  (%rbx),      %ymm0     /* c        = src(i,j,k..k+3)       */
        vmovupd  -8(%rbx),    %ymm1     /* km       = src(i,j,k-1..k+2)     */
        vmovupd  8(%rbx),     %ymm2     /* kp       = src(i,j,k+1..k+4)     */
        vmovupd  (%rbx,%r10), %ymm3     /* jm                                 */
        vmovupd  (%rbx,%r11), %ymm4     /* jp                                 */
        vmovupd  (%rbx,%r8),  %ymm5     /* im                                 */
        vmovupd  (%rbx,%r9),  %ymm6     /* ip                                 */

        vaddpd   %ymm0,%ymm0,%ymm7      /* 2*c                              */
        vaddpd   %ymm2,%ymm1,%ymm8      /* km + kp                          */
        vsubpd   %ymm7,%ymm8,%ymm8      /* dk = km - 2c + kp                */
        vaddpd   %ymm4,%ymm3,%ymm9      /* jm + jp                          */
        vsubpd   %ymm7,%ymm9,%ymm9      /* dj                               */
        vaddpd   %ymm6,%ymm5,%ymm3      /* im + ip                          */
        vsubpd   %ymm7,%ymm3,%ymm3      /* di                               */
        vaddpd   %ymm9,%ymm8,%ymm8      /* dk + dj                          */
        vaddpd   %ymm3,%ymm8,%ymm8      /* dk + dj + di                     */
        vmulpd   %ymm10,%ymm8,%ymm8     /* * 0.125                          */
        vaddpd   %ymm8,%ymm0,%ymm0      /* c + 0.125*(dk+dj+di)             */
        vmovupd  %ymm0, (%rbp)

        addq    $32, %rbx
        addq    $32, %rbp
        decq    %rdx
        jnz     .Lk_vec

        .p2align 4
.Lk_tail:
        testq   %rcx, %rcx
        je      .Lrow_done

        .p2align 4
.Lk_s:
        vmovsd  (%rbx),      %xmm0
        vmovsd  -8(%rbx),    %xmm1
        vmovsd  8(%rbx),     %xmm2
        vmovsd  (%rbx,%r10), %xmm3
        vmovsd  (%rbx,%r11), %xmm4
        vmovsd  (%rbx,%r8),  %xmm5
        vmovsd  (%rbx,%r9),  %xmm6

        vaddsd  %xmm0,%xmm0,%xmm7
        vaddsd  %xmm2,%xmm1,%xmm8
        vsubsd  %xmm7,%xmm8,%xmm8       /* dk                               */
        vaddsd  %xmm4,%xmm3,%xmm9
        vsubsd  %xmm7,%xmm9,%xmm9       /* dj                               */
        vaddsd  %xmm6,%xmm5,%xmm3
        vsubsd  %xmm7,%xmm3,%xmm3       /* di                               */
        vaddsd  %xmm9,%xmm8,%xmm8
        vaddsd  %xmm3,%xmm8,%xmm8       /* dk + dj + di                     */
        vmulsd  %xmm10,%xmm8,%xmm8      /* * 0.125                          */
        vaddsd  %xmm8,%xmm0,%xmm0
        vmovsd  %xmm0, (%rbp)

        addq    $8, %rbx
        addq    $8, %rbp
        decq    %rcx
        jnz     .Lk_s

.Lrow_done:
        /* after the k-loop the cursors sit on (i,j,n-1); step to (i,j+1,1) */
        addq    $16, %rbx
        addq    $16, %rbp
        decq    %rax
        jnz     .Lj

        /* now at (i,n-1,1); step to (i+1,1,1)  (+2 rows) */
        leaq    (%rbx,%r11,2), %rbx
        leaq    (%rbp,%r11,2), %rbp
        decq    %r14
        jnz     .Li

        /* next sweep: exchange the roles of the two buffers */
        movq    %rdi, %rdx
        movq    %rsi, %rdi
        movq    %rdx, %rsi
        decq    %r15
        jnz     .Lsweep

        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
.Lret:
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .align 8
.LC0:
        .double 0.125

        .section .note.GNU-stack,"",@progbits
