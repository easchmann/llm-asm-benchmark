/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * x86-64 System V, GNU as (AT&T syntax), SSE2 + AVX.
 *
 * Stencil applied to every interior point (1..n-2 in each dimension):
 *
 *   f(u) = 0.125*(u[i+1,j,k] - 2*u[i,j,k] + u[i-1,j,k])
 *        + 0.125*(u[i,j+1,k] - 2*u[i,j,k] + u[i,j-1,k])
 *        + 0.125*(u[i,j,k+1] - 2*u[i,j,k] + u[i,j,k-1])
 *        + u[i,j,k];
 *
 * Each time step performs  A->B  then  B->A  sweeps.
 * 
 * Registers used outside the loop body:
 *   %rdi  tsteps (count down)
 *   %rsi  n-2   (number of interior points per dimension)
 *   %rdx  A base, %rcx  B base
 *   %r13  row stride   (8*n)          %r15  -row stride
 *   %r14  plane stride (8*n*n)        %r12  -plane stride
 */

        .macro  SWEEP SRC, DST
        movq    \SRC, %r8
        movq    \DST, %r9
        addq    %r14, %r8                   /* i = 1          */
        addq    %r14, %r9
        addq    %r13, %r8                   /* j = 1          */
        addq    %r13, %r9

        movq    %rsi, %rbp                  /* i counter = n-2 */
.Li\@:
        movq    %rsi, %rbx                  /* j counter = n-2 */
.Lj\@:

        /* ---------- 4 elements at a time along k (AVX) ---------- */
        movq    %rsi, %rax
        shrq    $2, %rax                    /* (n-2)/4 chunks   */
        testq   %rax, %rax
        je      .Lvend\@
.Lvec\@:
        vmovupd -8(%r8), %ymm0              /* u[k-1 .. k+2]    */
        vmovupd  0(%r8), %ymm1              /* u[k   .. k+3]    */
        vmovupd  8(%r8), %ymm2              /* u[k+1 .. k+4]    */
        vmulpd  .Lc_m2(%rip), %ymm1, %ymm7  /* m = -2.0*cur     */

        /* k direction */
        vaddpd  %ymm7, %ymm2, %ymm3
        vaddpd  %ymm0, %ymm3, %ymm3
        vmulpd  .Lc_h(%rip), %ymm3, %ymm3   /* t3               */

        /* j direction */
        vmovupd (%r8,%r13), %ymm0
        vmovupd (%r8,%r15), %ymm2
        vaddpd  %ymm7, %ymm0, %ymm4
        vaddpd  %ymm2, %ymm4, %ymm4
        vmulpd  .Lc_h(%rip), %ymm4, %ymm4   /* t2               */

        /* i direction */
        vmovupd (%r8,%r14), %ymm0
        vmovupd (%r8,%r12), %ymm2
        vaddpd  %ymm7, %ymm0, %ymm5
        vaddpd  %ymm2, %ymm5, %ymm5
        vmulpd  .Lc_h(%rip), %ymm5, %ymm5   /* t1               */

        /* ((t1 + t2) + t3) + cur  -- exactly the C evaluation order */
        vaddpd  %ymm4, %ymm5, %ymm6
        vaddpd  %ymm3, %ymm6, %ymm6
        vaddpd  %ymm1, %ymm6, %ymm6
        vmovupd %ymm6, (%r9)

        addq    $32, %r8
        addq    $32, %r9
        decq    %rax
        jne     .Lvec\@

.Lvend\@:
        /* ---------- remainder (0..3) elements, scalar ---------- */
        movq    %rsi, %r10
        andq    $3, %r10
        testq   %r10, %r10
        je      .Lrowend\@
.Lscalar\@:
        vmovsd  (%r8), %xmm8
        vmulsd  .Lc_m2(%rip), %xmm8, %xmm0  /* m = -2.0*cur     */

        vmovsd  (%r8,%r14), %xmm5
        vaddsd  %xmm0, %xmm5, %xmm5
        vaddsd  (%r8,%r12), %xmm5, %xmm5
        vmulsd  .Lc_h(%rip), %xmm5, %xmm5   /* t1 (i)           */

        vmovsd  (%r8,%r13), %xmm3
        vaddsd  %xmm0, %xmm3, %xmm3
        vaddsd  (%r8,%r15), %xmm3, %xmm3
        vmulsd  .Lc_h(%rip), %xmm3, %xmm3   /* t2 (j)           */

        vmovsd  8(%r8), %xmm1
        vaddsd  %xmm0, %xmm1, %xmm1
        vaddsd  -8(%r8), %xmm1, %xmm1
        vmulsd  .Lc_h(%rip), %xmm1, %xmm1   /* t3 (k)           */

        vaddsd  %xmm3, %xmm5, %xmm5
        vaddsd  %xmm1, %xmm5, %xmm5
        vaddsd  %xmm8, %xmm5, %xmm5
        vmovsd  %xmm5, (%r9)

        addq    $8, %r8
        addq    $8, %r9
        decq    %r10
        jne     .Lscalar\@

.Lrowend\@:
        addq    $16, %r8                    /* next row, k = 1  */
        addq    $16, %r9
        decq    %rbx
        jne     .Lj\@

        addq    %r13, %r8                   /* next i plane     */
        addq    %r13, %r8
        addq    %r13, %r9
        addq    %r13, %r9
        decq    %rbp
        jne     .Li\@
        .endm

        .text
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B */
        movq    %rsi, %rax
        leaq    (,%rax,8), %r13             /* row stride   = 8*n     */
        imulq   %rsi, %rax                  /* n*n                    */
        leaq    (,%rax,8), %r14             /* plane stride = 8*n*n   */
        movq    %r13, %r15
        negq    %r15
        movq    %r14, %r12
        negq    %r12
        subq    $2, %rsi                    /* n-2                    */

        testq   %rdi, %rdi
        je      .Ldone

.Ltloop:
        SWEEP   %rdx, %rcx                  /* A -> B */
        SWEEP   %rcx, %rdx                  /* B -> A */
        decq    %rdi
        jne     .Ltloop

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .align 32
.Lc_h:  .double 0.125, 0.125, 0.125, 0.125
.Lc_m2: .double -2.0, -2.0, -2.0, -2.0

        .section .note.GNU-stack,"",@progbits
