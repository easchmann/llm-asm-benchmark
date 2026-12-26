/*
 * void jacobi2d(long tsteps, long n, double *A, double *B);
 *
 * A and B are n x n, row major: element (i,j) is at index i*n + j.
 *
 * Every half step computes, for 1 <= i,j <= n-2,
 *     dst[i][j] = 0.2 * (src[i][j] + src[i][j-1] + src[i][j+1]
 *                        + src[i-1][j] + src[i+1][j])
 * starting with src = A, dst = B and swapping the roles of A and B
 * after every half step (2 * tsteps half steps in total).
 * The border rows and columns are never written, the two arrays do
 * not overlap and the interior between the two half steps of a step
 * is untouched, so this is a pure Jacobi sweep.
 *
 * System V: tsteps = rdi, n = rsi, A = rdx, B = rcx.
 * Only rbx and r12 are callee saved and are restored before returning.
 */

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        pushq   %rbx
        pushq   %r12

        leaq    (%rdi,%rdi), %rdi        /* rdi = 2 * tsteps half steps */
        testq   %rdi, %rdi
        jle     .Ldone

        vbroadcastsd .LC0(%rip), %ymm15  /* ymm15 = 0.2 in all lanes */

.Lhalf:                                  /* one half step: rdx -> rcx */
        movq    %rsi, %rax
        shlq    $3, %rax                 /* rax = 8 * n, row stride */
        movq    %rdx, %rbx               /* source row i-1 = row 0  */
        leaq    (%rdx,%rax), %r10        /* source row i   = row 1  */
        leaq    (%rdx,%rax,2), %r12      /* source row i+1 = row 2  */
        leaq    (%rcx,%rax), %r11        /* destination row i       */
        movq    $1, %r8                  /* i = 1 */

.Lrow:                                     /* interior rows i = 1 .. n-2 */
        movq    $1, %r9                  /* j = 1 */
        movq    %rsi, %rax
        subq    $2, %rax
        andq    $-4, %rax
        incq    %rax                     /* rax = 1 + ((n-2) & -4) */
        cmpq    %rax, %r9
        jae     .Lscalar                 /* fewer than 4 interior columns */

/* four columns at a time: j .. j+3 */
.Lvec:
        vmovupd  (%r10,%r9,8), %ymm0        /* centre  */
        vmovupd  -8(%r10,%r9,8), %ymm1      /* left    */
        vaddpd   %ymm1, %ymm0, %ymm0
        vmovupd  8(%r10,%r9,8), %ymm1       /* right   */
        vaddpd   %ymm1, %ymm0, %ymm0
        vmovupd  (%rbx,%r9,8), %ymm1        /* up      */
        vaddpd   %ymm1, %ymm0, %ymm0
        vmovupd  (%r12,%r9,8), %ymm1        /* down    */
        vaddpd   %ymm1, %ymm0, %ymm0
        vmulpd   %ymm15, %ymm0, %ymm0       /* * 0.2   */
        vmovupd  %ymm0, (%r11,%r9,8)
        addq    $4, %r9
        cmpq    %rax, %r9
        jb      .Lvec

/* remaining (n-2) mod 4 columns, one at a time */
.Lscalar:
        movq    %rsi, %rax
        decq    %rax                       /* rax = n - 1, exclusive bound */
        cmpq    %rax, %r9
        jae     .Lrowend
.Lscan:
        vmovsd  (%r10,%r9,8), %xmm0        /* centre */
        vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0
        vaddsd  8(%r10,%r9,8), %xmm0, %xmm0
        vaddsd  (%rbx,%r9,8), %xmm0, %xmm0
        vaddsd  (%r12,%r9,8), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11,%r9,8)
        incq    %r9
        cmpq    %rax, %r9
        jb      .Lscan

.Lrowend:
        movq    %rsi, %r9
        shlq    $3, %r9                    /* r9 = 8 * n */
        addq    %r9, %r10
        addq    %r9, %rbx
        addq    %r9, %r12
        addq    %r9, %r11
        incq    %r8
        cmpq    %rax, %r8                  /* rax still holds n-1 */
        jb      .Lrow

        xchg    %rdx, %rcx                 /* swap source and destination */
        decq    %rdi
        jnz     .Lhalf

.Ldone:
        vzeroupper
        popq    %r12
        popq    %rbx
        ret
        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .align  8
.LC0:
        .quad   0x3FC999999999999A          /* 0.2 */

        .section .note.GNU-stack,"",@progbits
