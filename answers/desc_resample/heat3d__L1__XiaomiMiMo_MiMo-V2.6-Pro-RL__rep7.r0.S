/*
 * heat3d(long tsteps, long n, double *A, double *B)
 *
 * SysV AMD64:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Arrays are n x n x n, element (i,j,k) at ((i*n)+j)*n + k (k fastest).
 * Every time step performs two Jacobi sweeps: B <- stencil(A), then
 * A <- stencil(B).  All results are obtained with

 *      dst = 0.25*center + 0.125*(6 neighbouring values)

 * (mathematically identical to the given expression).
 *
 * The k direction is vectorised with AVX 256-bit loads (4 doubles).
 * One running pointer (rax) serves all seven accesses, with the
 * neighbour displacements kept in index registers:
 *   rsi = -row   (i, j-1, k)        rdi = +row   (i, j+1, k)
 *   r11 = -plane (i-1, j, k)        r10 = +plane (i+1, j, k)
 *   r9  = B - A  (destination address = source address + r9)
 */

        .text
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r15            /* r15 = time step counter        */
        leaq    (,%rsi,8), %rdi       /* rdi = 8*n = bytes per row      */
        movq    %rsi, %r10
        imulq   %rdi, %r10            /* r10 = 8*n*n = bytes per plane  */
        leaq    -2(%rsi), %r8         /* r8  = n-2 = interior length    */
        movq    %rdi, %rsi
        negq    %rsi                  /* rsi = -bytes per row           */
        movq    %r10, %r11
        negq    %r11                  /* r11 = -bytes per plane         */
        movq    %rcx, %r9
        subq    %rdx, %r9             /* r9  = B - A (constant offset)  */

        vbroadcastsd .LC0(%rip), %ymm14   /* 0.125 * {1,1,1,1}         */
        vbroadcastsd .LC1(%rip), %ymm15   /* 0.25  * {1,1,1,1}         */

        testq   %r8, %r8              /* n <= 2 -> no interior          */
        jle     .Ldone
        testq   %r15, %r15            /* tsteps <= 0 -> nothing to do   */
        jle     .Ldone

        .p2align 4
.Ltstep:
        movl    $2, %ecx              /* two sweeps per time step       */

        .p2align 4
.Lpass:                             /* one sweep:  *(rdx+r9) <- stencil(rdx) */
        movq    %r8, %rbp             /* i counter = n-2                */
        leaq    (%rdx,%r10), %rbx     /* row (1,0,0)                    */
        addq    %rdi, %rbx            /* row (1,1,0)                    */

        .p2align 4
.Li:
        movq    %r8, %r12             /* j counter = n-2                */

        .p2align 4
.Lj:
        leaq    8(%rbx), %rax         /* rax -> (i,j,1)                 */
        movq    %r8, %r14
        shrq    $2, %r14              /* vector chunks = (n-2)/4        */
        testq   %r14, %r14
        je      .Ltail_init

        .p2align 4
.Lvec:                              /* four consecutive k points      */
        vmovupd  -8(%rax), %ymm0      /* C[k-1..k+2]                    */
        vaddpd    8(%rax), %ymm0, %ymm3  /* C[k-1]+C[k+1], ...          */
        vmovupd  (%rax,%rsi), %ymm4   /* (i,j-1,*)                      */
        vaddpd   (%rax,%rdi), %ymm4, %ymm5 /* (i,j+1,*) + (i,j-1,*)     */
        vaddpd   %ymm5, %ymm3, %ymm3
        vmovupd  (%rax,%r11), %ymm7   /* (i-1,j,*)                      */
        vaddpd   (%rax,%r10), %ymm7, %ymm7 /* (i+1,j,*) + (i-1,j,*)     */
        vaddpd   %ymm7, %ymm3, %ymm3  /* sum of the six neighbours      */
        vmovupd  (%rax), %ymm1        /* centre values                  */
        vmulpd   %ymm14, %ymm3, %ymm3 /* * 0.125                        */
        vmulpd   %ymm15, %ymm1, %ymm1 /* * 0.25                         */
        vaddpd   %ymm1, %ymm3, %ymm3
        vmovupd  %ymm3, (%rax,%r9)    /* store to the destination array */
        addq     $32, %rax
        decq     %r14
        jnz      .Lvec

.Ltail_init:
        movq    %r8, %r13
        andq    $3, %r13              /* remaining k points             */
        testq   %r13, %r13
        je      .Lrow_done

        .p2align 4
.Ltail:
        vmovsd  -8(%rax), %xmm0
        vaddsd   8(%rax), %xmm0, %xmm0
        vaddsd  (%rax,%rsi), %xmm0, %xmm0
        vaddsd  (%rax,%rdi), %xmm0, %xmm0
        vaddsd  (%rax,%r11), %xmm0, %xmm0
        vaddsd  (%rax,%r10), %xmm0, %xmm0
        vmulsd  %xmm14, %xmm0, %xmm0  /* * 0.125                        */
        vmovsd  (%rax), %xmm1
        vmulsd  %xmm15, %xmm1, %xmm1  /* * 0.25                         */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rax,%r9)
        addq     $8, %rax
        decq    %r13
        jnz     .Ltail

.Lrow_done:
        addq    %rdi, %rbx            /* next row (i,j+1,0)             */
        decq    %r12
        jnz     .Lj
        leaq    (%rbx,%rdi,2), %rbx   /* to row (i+1,1,0)               */
        decq    %rbp
        jnz     .Li

        addq    %r9, %rdx             /* new source = old destination   */
        negq    %r9
        decq    %rcx
        jnz     .Lpass

        decq    %r15
        jnz     .Ltstep

.Ldone:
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
        .balign 8
.LC0:   .double 0.125
.LC1:   .double 0.25

        .section .note.GNU-stack,"",@progbits
