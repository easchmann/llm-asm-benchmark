/* jacobi1d(tsteps, n, A, B)
 *
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * One full time step:
 *   B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0   for i = 1 .. n-2
 *   A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0   for i = 1 .. n-2
 *
 * The stencil is evaluated with 256-bit vector code (3 unaligned loads,
 * 2 adds, 1 divide, 1 store per 4 results) and a scalar tail.  Bit-exact
 * with the scalar C reference: the additions are performed left to right
 * ((x0+x1)+x2) and the division by 3.0 is a real division, not a
 * multiplication by the reciprocal.
 *
 * Registers used:
 *   rdi = tsteps counter, rsi = n (untouched), rdx = A, rcx = B
 *   rax = i, r8 = n-5 (last vector start), r9 = &SRC[i-1], r10 = n-2
 *   ymm3 = {3.0,3.0,3.0,3.0}, xmm3 = 3.0
 */

        .text

/* sweep3 SRC, DST : DST[i] = (SRC[i-1]+SRC[i]+SRC[i+1])/3, i = 1..n-2 */
        .macro  sweep3  SRC, DST

        lea     -1(%rsi), %r10          /* r10 = n-2 : last written index  */
        lea     -5(%rsi), %r8           /* r8  = n-5 : last 4-wide start   */
        movq    $1, %rax                /* i = 1                           */
        cmpq    %rax, %r8               /* n-5 ? i                         */
        jl      .Lsc\@                  /* no room for a full vector       */

        .p2align 4
.Lvl\@:
        lea     -8(\SRC,%rax,8), %r9    /* r9 = &SRC[i-1]                  */
        vmovupd (%r9), %ymm0            /* SRC[i-1 .. i+2]                 */
        vmovupd 8(%r9), %ymm1           /* SRC[i   .. i+3]                 */
        vmovupd 16(%r9), %ymm2          /* SRC[i+1 .. i+4]                 */
        vaddpd  %ymm1, %ymm0, %ymm0     /* (SRC[i-1]+SRC[i])               */
        vaddpd  %ymm2, %ymm0, %ymm0     /* ((x0+x1)+x2)                    */
        vdivpd  %ymm3, %ymm0, %ymm0     /* / 3.0                           */
        vmovupd %ymm0, (\DST,%rax,8)    /* DST[i .. i+3]                   */
        addq    $4, %rax
        cmpq    %rax, %r8               /* n-5 ? i                         */
        jge     .Lvl\@                  /* while i <= n-5                  */

.Lsc\@: cmpq    %rax, %r10              /* n-2 ? i                         */
        jl      .Lsw\@                  /* i > n-2 : nothing left          */
.Lsl\@:
        vmovsd  -8(\SRC,%rax,8), %xmm0  /* SRC[i-1]                        */
        vaddsd  (\SRC,%rax,8), %xmm0, %xmm0
        vaddsd  8(\SRC,%rax,8), %xmm0, %xmm0
        vdivsd  %xmm3, %xmm0, %xmm0
        vmovsd  %xmm0, (\DST,%rax,8)    /* DST[i]                          */
        addq    $1, %rax
        cmpq    %rax, %r10
        jge     .Lsl\@                  /* while i <= n-2                  */
.Lsw\@:
        .endm

        .globl  jacobi1d
        .type   jacobi1d, @function
        .p2align 4
jacobi1d:
        vmovupd .LC0(%rip), %ymm3       /* ymm3 = {3,3,3,3}, xmm3 = 3.0    */
        testq   %rdi, %rdi              /* tsteps <= 0 ?                   */
        jle     .Lout
.Ltop:
        sweep3  %rdx, %rcx              /* B[i] <- A                       */
        sweep3  %rcx, %rdx              /* A[i] <- B                       */
        decq    %rdi
        jne     .Ltop
.Lout:
        vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .align  32
.LC0:
        .double 3.0
        .double 3.0
        .double 3.0
        .double 3.0

        .section .note.GNU-stack,"",@progbits
