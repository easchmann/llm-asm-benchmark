    /* heat3d.S - 3D heat propagation
     * void heat3d(long tsteps, long n, double *A, double *B)
     * SysV: rdi=tsteps, rsi=n, rdx=A, rcx=B
     *
     * The work is split into 2*tsteps half-steps, each of which copies the
     * stencil from a "source" grid to a "destination" grid and then swaps the
     * two pointers.  Inside a half-step only the source is read and only the
     * destination is written, so the i/j/k loops may be traversed in any order.
     *
     * Register use (all 15 non-RSP GPRs):
     *   rdi = remaining half-steps       rsi = n
     *   rdx = source base (this half)    rcx = destination base (this half)
     *   r8,i-loop countdown (n-2)        r9, j-loop countdown (n-2)
     *   rax = src line (i,j,0)           r14 = dst line (i,j,0)
     *   rbx = src line (i-1,j,0)         rbp = src line (i+1,j,0)
     *   r12 = src line (i,j-1,0)         r13 = src line (i,j+1,0)
     *   r10 = k  (also a temporary)      r11 = loop limit
     *   r15 = 8*n*n (bytes per i-plane)
     * ymm15 = 0.125 broadcast, ymm0..ymm3 / xmm0..xmm3 are temporaries.
     *
     * Note: the vector loop limit (1+((n-2)&-4)) is recomputed for every
     * (i,j) because the scalar loop needs r11 as well (n-1).
     */

    .section .rodata
    .p2align 5
.LC0:
    .double 0.125

    .text
    .globl  heat3d
    .type   heat3d, @function
heat3d:
    subq    $8, %rsp                /* keep RSP 16-byte aligned */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vbroadcastsd .LC0(%rip), %ymm15

    leaq    (%rdi,%rdi), %rdi       /* half-steps = 2 * tsteps */
    testq   %rdi, %rdi
    jz      .Ldone

.Lhalf:
    /* r15 = 8*n*n */
    leaq    (,%rsi,8), %r15
    imulq   %rsi, %r15

    /* cursors at line (1,1): base + 8*n + 8*n*n */
    leaq    (%rdx,%rsi,8), %rax
    addq    %r15, %rax
    leaq    (%rcx,%rsi,8), %r14
    addq    %r15, %r14

    leaq    -2(%rsi), %r8           /* i iterations: n-2 */
.Li:
    leaq    -2(%rsi), %r9           /* j iterations: n-2 */
.Lj:
    /* vector part limit: k = 1, 5, ... while k < 1+((n-2)&-4) */
    leaq    -2(%rsi), %r11
    andq    $-4, %r11
    incq    %r11

    /* neighbour line bases */
    leaq    (,%rsi,8), %r10         /* 8*n */
    movq    %rax, %r12
    subq    %r10, %r12              /* src (i, j-1) */
    leaq    (%rax,%r10), %r13       /* src (i, j+1) */
    movq    %rax, %rbx
    subq    %r15, %rbx              /* src (i-1, j) */
    leaq    (%rax,%r15), %rbp       /* src (i+1, j) */

    movq    $1, %r10                /* k = 1 */
    cmpq    %r11, %r10
    jge     .Lscalar

    /* ---- 4 elements at a time over k ---- */
.Lvloop:
    vmovupd (%rax,%r10,8), %ymm0    /* c = A(i,j,k..k+3)        */
    vaddpd  %ymm0, %ymm0, %ymm1     /* 2c                       */

    vmovupd (%rbp,%r10,8), %ymm2    /* A(i+1,j,k)               */
    vsubpd  %ymm1, %ymm2, %ymm2     /* A(i+1,j,k) - 2c          */
    vaddpd  (%rbx,%r10,8), %ymm2, %ymm2 /*  + A(i-1,j,k)        */
    vmulpd  %ymm15, %ymm2, %ymm2

    vmovupd (%r13,%r10,8), %ymm3    /* A(i,j+1,k)               */
    vsubpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%r12,%r10,8), %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    vmovupd 8(%rax,%r10,8), %ymm3   /* A(i,j,k+1)               */
    vsubpd  %ymm1, %ymm3, %ymm3     /* A(i,j,k+1) - 2c          */
    vaddpd  -8(%rax,%r10,8), %ymm3, %ymm3 /* + A(i,j,k-1)       */
    vmulpd  %ymm15, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    vaddpd  %ymm0, %ymm2, %ymm2     /* + c                      */
    vmovupd %ymm2, (%r14,%r10,8)

    addq    $4, %r10
    cmpq    %r11, %r10
    jl      .Lvloop

    /* ---- remainder of k: one element at a time ---- */
.Lscalar:
    leaq    -1(%rsi), %r11          /* k < n-1 */
.Lsloop:
    cmpq    %r11, %r10
    jge     .Lkdone

    vmovsd  (%rax,%r10,8), %xmm0    /* c */
    vaddsd  %xmm0, %xmm0, %xmm1     /* 2c */

    vmovsd  (%rbp,%r10,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rbx,%r10,8), %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2

    vmovsd  (%r13,%r10,8), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%r12,%r10,8), %xmm3, %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    vmovsd  8(%rax,%r10,8), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    vaddsd  -8(%rax,%r10,8), %xmm3, %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    vaddsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r14,%r10,8)

    incq    %r10
    jmp     .Lsloop

.Lkdone:
    /* next j: cursors advance by 8*n */
    leaq    (%rax,%rsi,8), %rax
    leaq    (%r14,%rsi,8), %r14
    decq    %r9
    jnz     .Lj

    /* next row i: from line(i,n-1) to line(i+1,1) = + 16*n */
    imulq   $16, %rsi, %r10
    addq    %r10, %rax
    addq    %r10, %r14
    decq    %r8
    jnz     .Li

    /* swap source and destination for the next half-step */
    xchg    %rdx, %rcx
    decq    %rdi
    jnz     .Lhalf

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    addq    $8, %rsp
    ret

    .size   heat3d, .-heat3d
    .section .note.GNU-stack,"",@progbits
