/*
 * jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64 ABI:  rdi = tsteps,  rsi = n,  rdx = A,  rcx = B
 *
 * A and B are n x n row-major matrices (row stride = 8*n bytes).  Every half
 * step replaces every interior element of the destination matrix by
 *
 *     D[i][j] = 0.2 * ( S[i][j] + S[i][j-1] + S[i][j+1]
 *                       + S[i-1][j] + S[i+1][j] ),   1 <= i,j <= n-2
 *
 * first with S = A, D = B, then with S = B, D = A.  Border rows/columns are
 * never written.  Each half step only reads from one matrix and only writes to
 * the other, so stored values can never influence a read of the same step.
 *
 * The sweep loop uses this addressing scheme (%rax = source "up" row pointer
 * at column j, %rcx = the matching destination pointer, %r8 = row stride):
 *
 *     src[i-1][j  ]   (  0)(%rax)
 *     src[i  ][j-1]   ( -8)(%rax,%r8)
 *     src[i  ][j  ]   (  0)(%rax,%r8)
 *     src[i  ][j+1]   ( +8)(%rax,%r8)
 *     src[i+1][j  ]   (  0)(%rax,%r8,2)
 *     dst[i  ][j  ]   (  0)(%rcx,%r8)
 *
 * Columns 1 .. 4*V (V = ((n-2)>>2)) are processed four at a time with ymm
 * registers; the remaining (n-2)&3 columns are handled with scalar AVX
 * operations.  After a row has been processed both pointers sit at column
 * n-1, so the next row starts exactly 16 bytes later.
 *
 * Register map (fixed for the whole function):
 *   %r8  row stride in bytes          %rbx rows left in current sweep
 *   %r9  source matrix base           %rax source row pointer
 *   %r10 destination matrix base      %rcx destination row pointer
 *   %r11 half steps left              %rdi inner loop counter
 *   %r12 vector iterations per row    %r13 scalar leftovers per row
 *   %ymm15 = [0.2, 0.2, 0.2, 0.2]
 */

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function
        .p2align 4
jacobi2d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13

        /* defensive: nothing to do if n < 3 or tsteps < 1 */
        cmpq    $3, %rsi
        jl      .Ldone
        cmpq    $1, %rdi
        jl      .Ldone

        leaq    -2(%rsi), %r12              /* w = n-2 interior columns      */
        movq    %r12, %r13
        andq    $3, %r13                    /* scalar leftovers per row      */
        shrq    $2, %r12                    /* 4-wide vectors per row        */
        leaq    0(,%rsi,8), %r8             /* row stride in bytes           */
        movq    %rdx, %r9                   /* source matrix                 */
        movq    %rcx, %r10                  /* destination matrix            */
        leaq    (%rdi,%rdi), %r11           /* 2*tsteps half steps           */
        vbroadcastsd .LC0(%rip), %ymm15     /* four copies of 0.2            */

        .p2align 4
.Lsweep:
        leaq    8(%r9), %rax                /* src row i-1 (= row 0), col 1  */
        leaq    8(%r10), %rcx               /* dst row i-1, col 1            */
        movq    %r8, %rbx
        shrq    $3, %rbx
        subq    $2, %rbx                    /* rows i = 1 .. n-2             */

        .p2align 4
.Lrow:
        /* ------ four columns at a time ------------------------------- */
        movq    %r12, %rdi
        testq   %rdi, %rdi
        je      .Lvecdone
        .p2align 4
.Lvec:
        vmovupd  (%rax,%r8,1), %ymm0        /* center row i, cols j..j+3    */
        vaddpd   -8(%rax,%r8,1), %ymm0, %ymm0
        vaddpd    8(%rax,%r8,1), %ymm0, %ymm0
        vaddpd   (%rax), %ymm0, %ymm0       /* up  (row i-1)                */
        vaddpd   (%rax,%r8,2), %ymm0, %ymm0 /* down (row i+1)               */
        vmulpd   %ymm15, %ymm0, %ymm0       /* * 0.2                        */
        vmovupd  %ymm0, (%rcx,%r8,1)        /* store row i                  */
        addq     $32, %rax
        addq     $32, %rcx
        decq     %rdi
        jnz      .Lvec

.Lvecdone:
        /* ------ remaining 1..3 columns ------------------------------- */
        movq    %r13, %rdi
        testq   %rdi, %rdi
        je      .Lrowdone
        .p2align 4
.Lscalar:
        vmovsd   (%rax,%r8,1), %xmm0
        vaddsd   -8(%rax,%r8,1), %xmm0, %xmm0
        vaddsd    8(%rax,%r8,1), %xmm0, %xmm0
        vaddsd   (%rax), %xmm0, %xmm0
        vaddsd   (%rax,%r8,2), %xmm0, %xmm0
        vmulsd   %xmm15, %xmm0, %xmm0
        vmovsd   %xmm0, (%rcx,%r8,1)
        addq     $8, %rax
        addq     $8, %rcx
        decq     %rdi
        jnz      .Lscalar

.Lrowdone:
        addq    $16, %rax                   /* next row's column 1          */
        addq    $16, %rcx
        decq    %rbx
        jnz     .Lrow

        /* swap source and destination for the next half step            */
        movq    %r9, %rax
        movq    %r10, %r9
        movq    %rax, %r10
        decq    %r11
        jnz     .Lsweep

.Ldone:
        vzeroupper
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   jacobi2d, .-jacobi2d


        .section .rodata
        .align  32
.LC0:
        .double 0.2
        .double 0.2
        .double 0.2
        .double 0.2

        .section .note.GNU-stack,"",@progbits
