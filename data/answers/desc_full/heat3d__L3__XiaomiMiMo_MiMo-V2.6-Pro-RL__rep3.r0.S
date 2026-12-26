/*
 * heat3d.s
 *
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Layout:  A(i,j,k) at index (i*n + j)*n + k   (k is the fastest index).
 * Interior points only (1 <= i,j,k <= n-2) are written; boundaries are fixed.
 *
 * For every interior point and both directions A->B and B->A:
 *
 *      dst = src + 0.125 * ( (src(k-1) - 2*src + src(k+1))
 *                          + (src(j-1) - 2*src + src(j+1))
 *                          + (src(i-1) - 2*src + src(i+1)) )
 *
 * which is algebraically
 *
 *      dst = 0.125 * ( sum_of_6_neighbours + 2*src )
 *
 * (the multiplication by 1/8 is exact, so only one rounding occurs).
 */

        .text
        .p2align 4,,15
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        /* trivial cases */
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

        movq    %rsi, %r12              /* r12 = n                     */
        leaq    (%rdi,%rdi), %r15       /* r15 = 2*tsteps = #sweeps    */

        movq    %r12, %rax
        imulq   %r12, %rax              /* n*n                         */
        movq    %rax, %r9
        shlq    $3, %r9                 /* r9  = +8*n*n  (i+1 plane)   */
        movq    %r12, %r11
        shlq    $3, %r11                /* r11 = +8*n    (j+1 row)     */
        movq    %r9, %r8
        negq    %r8                     /* r8  = -8*n*n  (i-1 plane)   */
        movq    %r11, %r10
        negq    %r10                    /* r10 = -8*n    (j-1 row)     */

        /* byte offset of element (1,1,1) = 8*(n*n + n + 1) */
        leaq    8(%r9,%r11), %rax

        movq    %rdx, %rdi              /* rdi = base of first array   */
        movq    %rcx, %rsi              /* rsi = base of second array  */

        vmovddup .LC0(%rip), %ymm10     /* ymm10 = 0.125 in all lanes  */

        .p2align 4
.Lsweep:
        leaq    (%rdi,%rax), %rbx       /* src pointer: &src(1,1,1)    */
        leaq    (%rsi,%rax), %rbp       /* dst pointer: &dst(1,1,1)    */
        leaq    -2(%r12), %r13          /* i counter = n-2             */
.Li:
        leaq    -2(%r12), %r14          /* j counter = n-2             */
.Lj:
        leaq    -2(%r12), %rdx          /* kCount = n-2                */
        movq    %rdx, %rcx
        andq    $3, %rcx                /* scalar tail count (0..3)    */
        shrq    $2, %rdx                /* vector count                */
        testq   %rdx, %rdx
        je      .Lk_tail

        .p2align 4
.Lk_vec:
        vmovupd  (%rbx),      %ymm0     /* center k                    */
        vmovupd  -8(%rbx),    %ymm1     /* k-1                         */
        vmovupd  8(%rbx),     %ymm2     /* k+1                         */
        vmovupd  (%rbx,%r10), %ymm3     /* j-1                         */
        vmovupd  (%rbx,%r11), %ymm4     /* j+1                         */
        vmovupd  (%rbx,%r8),  %ymm5     /* i-1                         */
        vmovupd  (%rbx,%r9),  %ymm6     /* i+1                         */

        vaddpd   %ymm0,%ymm0,%ymm7      /* 2*center                    */
        vaddpd   %ymm1,%ymm7,%ymm7
        vaddpd   %ymm2,%ymm7,%ymm7
        vaddpd   %ymm3,%ymm7,%ymm7
        vaddpd   %ymm4,%ymm7,%ymm7
        vaddpd   %ymm5,%ymm7,%ymm7
        vaddpd   %ymm6,%ymm7,%ymm7      /* sum6 + 2*center             */
        vmulpd   %ymm10,%ymm7,%ymm7     /* * 0.125                     */
        vmovupd  %ymm7, (%rbp)

        addq     $32, %rbx
        addq     $32, %rbp
        decq     %rdx
        jnz      .Lk_vec

        .p2align 4
.Lk_tail:
        testq    %rcx, %rcx
        je       .Lrow_done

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
        vaddsd  %xmm1,%xmm7,%xmm7
        vaddsd  %xmm2,%xmm7,%xmm7
        vaddsd  %xmm3,%xmm7,%xmm7
        vaddsd  %xmm4,%xmm7,%xmm7
        vaddsd  %xmm5,%xmm7,%xmm7
        vaddsd  %xmm6,%xmm7,%xmm7
        vmulsd  %xmm10,%xmm7,%xmm7
        vmovsd  %xmm7, (%rbp)

        addq    $8, %rbx
        addq    $8, %rbp
        decq    %rcx
        jnz     .Lk_s

.Lrow_done:
        /* step to &src(i,j+1,1)  :  after the k loop we are at (i,j,n-1) */
        addq    $16, %rbx
        addq    $16, %rbp
        decq    %r14
        jnz     .Lj

        /* step to &src(i+1,1,1) : +2 rows = +2*rowStride bytes           */
        leaq    (%rbx,%r11,2), %rbx
        leaq    (%rbp,%r11,2), %rbp
        decq    %r13
        jnz     .Li

        /* next sweep: the roles of the two arrays are exchanged          */
        movq    %rdi, %rbx
        movq    %rsi, %rdi
        movq    %rbx, %rsi
        decq    %r15
        jnz     .Lsweep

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
