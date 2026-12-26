/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64:  %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
 *
 * A and B are n x n x n double arrays, (i,j,k) -> ((i*n + j)*n + k),
 * last index fastest.  Only interior points (1 <= i,j,k <= n-2) are
 * written, every tstep is two sweeps:  A -> B and then B -> A.
 *
 * Sweep updating dst from src, for interior points ("c" = src[i][j][k]):
 *
 *   dst[i][j][k] = c + 0.125 * ((src[i][j][k-1] + src[i][j][k+1] - 2*c)
 *                             + (src[i][j-1][k] + src[i][j+1][k] - 2*c)
 *                             + (src[i-1][j][k] + src[i+1][j][k] - 2*c))
 *
 * Innermost loop vectorises over k with 4 doubles (AVX) and advances two
 * pointers through the interior of a row; the scalar remainder (0..3
 * points) is done with SSE2 scalar ops.  No AVX-512, no calls.
 */

        .text

        .globl  heat3d
        .type   heat3d, @function

/*
 * One vector step: four points (i,j,k .. k+3).
 *   %rdx = &src[i][j][k]  (advanced by 32 on exit)
 *   %rcx = &dst[i][j][k]  (advanced by 32 on exit)
 *   %r12 = n (scale 8 -> +8n), %r13 = -n (scale 8 -> -8n)
 *   %r14 = +8*n*n, %r15 = -8*n*n, %ymm8 = 0.125 x 4
 */
        .macro  VEC
        vmovupd  (%rdx), %ymm0                 /* c                        */
        vmovupd  -8(%rdx), %ymm2               /* (i,j,k-1)                */
        vmovupd  8(%rdx), %ymm3                /* (i,j,k+1)                */
        vaddpd   %ymm3, %ymm2, %ymm1           /* s = left + right         */
        vaddpd   %ymm0, %ymm0, %ymm4           /* 2*c (exact)              */
        vsubpd   %ymm4, %ymm1, %ymm1           /* s -= 2c                  */
        vmovupd  (%rdx,%r13,8), %ymm2          /* (i,j-1,k)                */
        vaddpd   %ymm2, %ymm1, %ymm1
        vmovupd  (%rdx,%r12,8), %ymm2          /* (i,j+1,k)                */
        vaddpd   %ymm2, %ymm1, %ymm1
        vsubpd   %ymm4, %ymm1, %ymm1           /* s -= 2c                  */
        vmovupd  (%rdx,%r15), %ymm2            /* (i-1,j,k)                */
        vaddpd   %ymm2, %ymm1, %ymm1
        vmovupd  (%rdx,%r14), %ymm2            /* (i+1,j,k)                */
        vaddpd   %ymm2, %ymm1, %ymm1
        vsubpd   %ymm4, %ymm1, %ymm1           /* sum6 - 6*c               */
        vmulpd   %ymm8, %ymm1, %ymm1           /* * 0.125                  */
        vaddpd   %ymm0, %ymm1, %ymm1           /* + c                      */
        vmovupd  %ymm1, (%rcx)
        addq     $32, %rdx
        addq     $32, %rcx
        .endm

/*
 * One scalar step: single point.
 *   %rdx = &src[i][j][k]  (advanced by 8 on exit)
 *   %rcx = &dst[i][j][k]  (advanced by 8 on exit)
 */
        .macro  SCL
        vmovsd   (%rdx), %xmm0                 /* c                        */
        vmovsd   -8(%rdx), %xmm2               /* (i,j,k-1)                */
        vmovsd   8(%rdx), %xmm3                /* (i,j,k+1)                */
        vaddsd   %xmm3, %xmm2, %xmm1
        vaddsd   %xmm0, %xmm0, %xmm4           /* 2*c                      */
        vsubsd   %xmm4, %xmm1, %xmm1
        vmovsd   (%rdx,%r13,8), %xmm2          /* (i,j-1,k)                */
        vaddsd   %xmm2, %xmm1, %xmm1
        vmovsd   (%rdx,%r12,8), %xmm2          /* (i,j+1,k)                */
        vaddsd   %xmm2, %xmm1, %xmm1
        vsubsd   %xmm4, %xmm1, %xmm1
        vmovsd   (%rdx,%r15), %xmm2            /* (i-1,j,k)                */
        vaddsd   %xmm2, %xmm1, %xmm1
        vmovsd   (%rdx,%r14), %xmm2            /* (i+1,j,k)                */
        vaddsd   %xmm2, %xmm1, %xmm1
        vsubsd   %xmm4, %xmm1, %xmm1
        vmulsd   %xmm8, %xmm1, %xmm1           /* * 0.125                  */
        vaddsd   %xmm0, %xmm1, %xmm1           /* + c                      */
        vmovsd   %xmm1, (%rcx)
        addq     $8, %rdx
        addq     $8, %rcx
        .endm

        .p2align 4
heat3d:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* --- fixed registers for the whole run ------------------------- */
        movq    %rsi, %r13              /* %r13 =  n                       */
        imulq   %rsi, %rsi              /* %rsi =  n*n                     */
        leaq    (,%rsi,8), %r14         /* %r14 =  8*n*n  (i+1 plane)      */
        movq    %r14, %r15
        negq    %r15                    /* %r15 = -8*n*n  (i-1 plane)      */
        negq    %r13                    /* %r13 = -n      (j-1, scale 8)   */
        movq    %r13, %r12
        negq    %r12                    /* %r12 =  n      (j+1, scale 8)   */

        vmovapd .LC00125(%rip), %ymm8   /* 0.125 x 4                       */

        testq   %rdi, %rdi
        jle     .Ldone

        movq    %rdx, %r8               /* current source array            */
        movq    %rcx, %r9               /* current destination array       */

        .p2align 4
.Ltstep:
        movq    $2, %r11                /* two sweeps per tstep            */
.Lsweep:
        /* rdx, rcx -> first interior point (1,1,1)                       */
        leaq    8(%r8,%r12,8), %rdx     /* src base + 8n + 8               */
        addq    %r14, %rdx              /*          + 8n*n                 */
        leaq    8(%r9,%r12,8), %rcx     /* dst base + 8n + 8               */
        addq    %r14, %rcx              /*          + 8n*n                 */

        leaq    -2(%r12), %rax          /* #planes  (i = 1 .. n-2)         */
.Lplane:
        leaq    -2(%r12), %rbx          /* #rows    (j = 1 .. n-2)         */
.Lrow:
        /* n-2 points of this row, split in 4-wide vectors + scalar tail   */
        movq    %r12, %rsi
        subq    $2, %rsi                /* %rsi = n-2  (#points)           */
        movq    %rsi, %rbp
        andq    $3, %rbp                /* scalar tail length (0..3)       */
        shrq    $2, %rsi                /* vector chunks (may be 0)        */
        je      .Ltail
        testb   $1, %sil                /* odd chunk count -> one single   */
        jz      .Lpairs
        VEC
        decq    %rsi
.Lpairs:
        shrq    $1, %rsi                /* pairs of vectors left           */
        testq   %rsi, %rsi
        jz      .Ltail
        .p2align 4
.Lpair:
        VEC
        VEC
        decq    %rsi
        jnz     .Lpair
.Ltail:
        testq   %rbp, %rbp
        jz      .Lnextrow
.Lscalar:
        SCL
        decq    %rbp
        jnz     .Lscalar

.Lnextrow:
        /* pointers are at (i,j,n-1); skip it and (i,j+1,0)               */
        addq    $16, %rdx
        addq    $16, %rcx
        decq    %rbx
        jnz     .Lrow

        /* pointers are at (i,n-1,1); next is (i+1,1,1): + 2n doubles     */
        leaq    (%rdx,%r12,8), %rdx
        leaq    (%rdx,%r12,8), %rdx
        leaq    (%rcx,%r12,8), %rcx
        leaq    (%rcx,%r12,8), %rcx
        decq    %rax
        jnz     .Lplane

        /* second sweep of the tstep runs the other way around            */
        xchgq   %r8, %r9
        decq    %r11
        jnz     .Lsweep

        decq    %rdi
        jnz     .Ltstep

        vzeroupper
.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .align  32
.LC00125:
        .double 0.125, 0.125, 0.125, 0.125

        .section .note.GNU-stack,"",@progbits
