    .text
    .p2align 4
    .globl  heat3d
    .type   heat3d, @function
heat3d:
    /* System V args: rdi = tsteps, rsi = n, rdx = A, rcx = B */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $24, %rsp

    /* Derived constants */
    leaq    (%rdi,%rdi), %rbx        /* rbx  = 2*tsteps (sweep count)   */
    leaq    -2(%rsi), %rbp           /* rbp  = m = n-2 (interior size)  */
    leaq    0(,%rsi,8), %r15         /* r15  = strj = 8*n               */
    movq    %rsi, %r14
    imulq   %rsi, %r14
    shlq    $3, %r14                 /* r14  = stri = 8*n*n             */
    movq    %rdx, %r12               /* r12  = current source (A first) */
    movq    %rcx, %r13
    subq    %rdx, %r13               /* r13  = delta = dst-src (B-A)    */
    movq    %rbp, %rax
    andq    $-4, %rax
    shlq    $3, %rax
    movq    %rax, (%rsp)             /* kvend  = 8*(m & ~3)             */
    leaq    0(,%rbp,8), %rax
    movq    %rax, 8(%rsp)            /* rowend = 8*m                    */
    movq    %rbp, %rax
    imulq   %r15, %rax
    movq    %rax, 16(%rsp)           /* mstrj  = m*strj                 */
    vbroadcastsd .LC0(%rip), %ymm15  /* 0.125 in all 4 lanes            */

    /*
     * One generic sweep: reads r12, writes (r12+r13).
     * Iterated 2*tsteps times; each pass flips src/dst via delta.
     * Update uses B = 0.125 * (6 neighbors + 2*center).
     */
.Lsweep:
    leaq    (%r12,%r15), %rax        /*                    */
    leaq    8(%rax,%r14), %rax       /* rax = &src[1][1][1] */
    movq    %rbp, %rdi               /* i = m down to 1     */

.Li_loop:
    movq    %rbp, %rsi               /* j = m down to 1     */

.Lj_loop:
    leaq    (%rax,%r13), %rdx        /* dst row pointer     */
    movq    %rax, %r8
    subq    %r14, %r8                /* &src[i-1][j][1]     */
    movq    %rax, %r9
    addq    %r14, %r9                /* &src[i+1][j][1]     */
    movq    %rax, %r10
    subq    %r15, %r10               /* &src[i][j-1][1]     */
    movq    %rax, %r11
    addq    %r15, %r11               /* &src[i][j+1][1]     */
    xorl    %ecx, %ecx               /* koff = 0            */

    /* Vector loop: 4 doubles per iteration */
.Lk_vec:
    cmpq    (%rsp), %rcx             /* while koff < kvend  */
    jae     .Lk_vec_done
    vmovupd (%r8,%rcx), %ymm0        /* i-1 neighbor */
    vmovupd (%r9,%rcx), %ymm1        /* i+1 neighbor */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r10,%rcx), %ymm2       /* j-1 neighbor */
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd (%r11,%rcx), %ymm3       /* j+1 neighbor */
    vaddpd  %ymm3, %ymm0, %ymm0
    vmovupd -8(%rax,%rcx), %ymm4     /* k-1 neighbor */
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd 8(%rax,%rcx), %ymm5      /* k+1 neighbor */
    vaddpd  %ymm5, %ymm0, %ymm0
    vmovupd (%rax,%rcx), %ymm6       /* center       */
    vaddpd  %ymm6, %ymm0, %ymm0      /* add center twice */
    vaddpd  %ymm6, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0     /* * 0.125 */
    vmovupd %ymm0, (%rdx,%rcx)
    addq    $32, %rcx
    jmp     .Lk_vec
.Lk_vec_done:

    /* Scalar tail: m % 4 remaining elements (0..3) */
.Lk_tail:
    cmpq    8(%rsp), %rcx            /* while koff < rowend */
    jae     .Lk_tail_done
    vmovsd  (%r8,%rcx), %xmm0
    vmovsd  (%r9,%rcx), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%r10,%rcx), %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  (%r11,%rcx), %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    vmovsd  -8(%rax,%rcx), %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  8(%rax,%rcx), %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  (%rax,%rcx), %xmm6
    vaddsd  %xmm6, %xmm0, %xmm0
    vaddsd  %xmm6, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%rcx)
    addq    $8, %rcx
    jmp     .Lk_tail
.Lk_tail_done:

    addq    %r15, %rax               /* next j row */
    subq    $1, %rsi
    jnz     .Lj_loop

    addq    %r14, %rax               /* down one i plane      */
    subq    16(%rsp), %rax           /* rewind m j-rows       */
    subq    $1, %rdi
    jnz     .Li_loop

    /* End of sweep: swap roles of the two arrays */
    addq    %r13, %r12               /* src = array just written */
    negq    %r13                     /* delta flips sign         */
    subq    $1, %rbx
    jnz     .Lsweep

    vzeroupper
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   heat3d, .-heat3d

    .section .rodata.cst8,"aM",@progbits,8
    .align 8
.LC0:
    .quad   0x3FC0000000000000       /* 0.125 */
    .section .note.GNU-stack,"",@progbits
