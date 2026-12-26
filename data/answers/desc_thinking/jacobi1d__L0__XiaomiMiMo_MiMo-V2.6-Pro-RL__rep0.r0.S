/*  jacobi1d.S  --  x86-64 (SysV) implementation of a 1-D Jacobi sweep.
 *
 *  void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 *  %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
 *
 *  per time step:   B[i] = (A[i-1]+A[i]+A[i+1])/3   for i = 1..n-2
 *                   A[i] = (B[i-1]+B[i]+B[i+1])/3   for i = 1..n-2
 */

        .file   "jacobi1d.S"
        .text

        .globl  jacobi1d
        .type   jacobi1d, @function
        .p2align 4
jacobi1d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* r12 = tsteps            */
        movq    %rsi, %r13              /* r13 = n                 */
        movq    %rdx, %r14              /* r14 = A                 */
        movq    %rcx, %r15              /* r15 = B                 */

        cmpq    $3, %r13                /* nothing to do for n < 3 */
        jl      .Lret
        testq   %r12, %r12              /* or tsteps <= 0          */
        jle     .Lret

        /*  Vector chunks cover output indices 4j+1 .. 4j+4 and need to
         *  read src[4j] .. src[4j+5].  The highest index touched must be
         *  <= n-1, i.e. 4j+5 <= n-1  ->  j <= (n-6)/4.  Hence
         *      k = (n >= 6) ? (n-6)/4 + 1 : 0     full chunks.            */
        xorl    %ebx, %ebx
        cmpq    $6, %r13
        jl      .Lhave_k
        movq    %r13, %rbx
        subq    $6, %rbx
        shrq    $2, %rbx
        incq    %rbx                    /* rbx = k (chunk count)   */
.Lhave_k:

        vmovapd .Lthree(%rip), %ymm3    /* 3.0, 3.0, 3.0, 3.0      */

        .p2align 4
.Lt_loop:
        movq    %r14, %rdi              /* rd i = src = A          */
        movq    %r15, %rsi              /* rsi = dst = B           */
        movl    $2, %eax                /* two sweeps per step     */

        .p2align 4
.Lpass_loop:
        movq    %rdi, %rcx              /* rcx -> src[i-1] (i=1)   */
        leaq    8(%rsi), %rdx           /* rdx -> dst[i]           */

        testq   %rbx, %rbx
        jz      .Lvec_done
        movq    %rbx, %r8

        .p2align 4
.Lvec_loop:                             /* 4 results per iteration */
        vmovupd      (%rcx), %ymm0      /* src[i-1 .. i+2]         */
        vmovupd    8(%rcx), %ymm1      /* src[i   .. i+3]         */
        vmovupd   16(%rcx), %ymm2      /* src[i+1 .. i+4]         */
        vaddpd  %ymm1, %ymm0, %ymm0    /* (a + b)                 */
        vaddpd  %ymm2, %ymm0, %ymm0    /* ((a + b) + c)           */
        vdivpd  %ymm3, %ymm0, %ymm0    /* / 3.0                   */
        vmovupd %ymm0, (%rdx)           /* dst[i .. i+3]           */
        addq    $32, %rcx
        addq    $32, %rdx
        decq    %r8
        jnz     .Lvec_loop
.Lvec_done:

        /* scalar remainder: outputs left = (n-2) - 4k                 */
        movq    %r13, %r9
        subq    $2, %r9                 /* n - 2                   */
        movq    %rbx, %r10
        shlq    $2, %r10                /* 4k                      */
        subq    %r10, %r9
        jle     .Lpass_done

        .p2align 4
.Lsca_loop:
        vmovsd      (%rcx), %xmm0
        vaddsd    8(%rcx), %xmm0, %xmm0
        vaddsd   16(%rcx), %xmm0, %xmm0
        vdivsd  %xmm3, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx)
        addq    $8, %rcx
        addq    $8, %rdx
        decq    %r9
        jnz     .Lsca_loop
.Lpass_done:
        xchg    %rdi, %rsi              /* next sweep: src<->dst   */
        decl    %eax
        jnz     .Lpass_loop

        decq    %r12
        jnz     .Lt_loop

        vzeroupper
.Lret:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   jacobi1d, .-jacobi1d


        .section .rodata
        .p2align 5
.Lthree:
        .double 3.0
        .double 3.0
        .double 3.0
        .double 3.0

        .section .note.GNU-stack,"",@progbits
